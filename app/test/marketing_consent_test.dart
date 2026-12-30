import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dona_galleta/core/auth.dart';
import 'package:dona_galleta/core/site_pages.dart';
import 'package:dona_galleta/features/auth/login_screen.dart';
import 'package:dona_galleta/features/checkout/checkout_screen.dart';
import 'package:dona_galleta/features/profile/profile_screen.dart';
import 'package:dona_galleta/models/cart.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/api_client.dart';
import 'package:dona_galleta/repositories/cart_repository.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/repositories/profile_repository.dart';
import 'package:dona_galleta/widgets/form_validation.dart';
import 'package:dona_galleta/widgets/marketing_consent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:url_launcher/url_launcher.dart';

class _MemoryStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => null;

  @override
  Future<void> write(AuthSession? session) async {}
}

class _FixedCart extends CartNotifier {
  @override
  Future<Cart> build() async => Cart([
    CartItem.fromJson({
      'id': 'c1',
      'quantity': 1,
      'customization': '',
      'product_variants': {
        'id': 'v1',
        'product_id': 'p1',
        'name': 'Default',
        'options': {},
        'price_cents': null,
        'products': {
          'id': 'p1',
          'name': 'Bola',
          'slug': 'bola',
          'base_price_cents': 2000,
          'product_images': [],
        },
      },
    }),
  ]);
}

const _order = {
  'id': 'o1',
  'order_number': 1,
  'status': 'received',
  'subtotal_cents': 2000,
  'shipping_cents': 0,
  'total_cents': 2000,
  'shipping_name': 'Ana',
  'created_at': '2026-12-29T10:00:00Z',
  'order_items': <Object>[],
};

const _unanswered = 'Elige Sí o No para continuar';

/// Which address gets the emails, when the order has another one.
const _notice =
    'Si eliges Sí, las recibirás en ana@example.com, el email de tu cuenta, '
    'no en el de este pedido.';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// The profile the API answers with; no `marketing_opt_in` when null.
Map<String, dynamic> _me({bool? optIn, String email = 'ana@example.com'}) => {
  'id': 'u1',
  'email': email,
  'full_name': 'Ana',
  'is_admin': false,
  'marketing_opt_in': ?optIn,
};

void main() {
  late List<http.Request> requests;

  Iterable<http.Request> sent(String method, String path) =>
      requests.where((r) => r.method == method && r.url.path == path);
  Map<String, dynamic> body(http.Request request) =>
      jsonDecode(request.body) as Map<String, dynamic>;

  final question = find.byType(MarketingQuestionField);
  bool? answer(WidgetTester tester) =>
      tester.widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>)).groupValue;

  final box = find.byType(MarketingConsentField);
  bool ticked(WidgetTester tester) =>
      tester.widget<MarketingConsentField>(box).value;

  /// Opens [screen] with every API request answered by [respond].
  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen,
    FutureOr<http.Response> Function(http.Request request) respond, {
    bool signedIn = true,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    requests = [];
    final api = ApiClient(
      baseUrl: 'https://shop.test',
      httpClient: MockClient((request) async {
        requests.add(request);
        return respond(request);
      }),
    );
    await tester.pumpWidget(
      ProviderScope(
        // Failed requests are not retried in the background.
        retry: (_, _) => null,
        overrides: [
          sessionStoreProvider.overrideWithValue(_MemoryStore()),
          authApiClientProvider.overrideWithValue(api),
          apiClientProvider.overrideWithValue(api),
          if (signedIn)
            currentUserProvider.overrideWithValue(
              const AuthUser(id: 'u1', email: 'ana@example.com'),
            ),
          cartProvider.overrideWith(_FixedCart.new),
          shopSettingsProvider.overrideWith(
            (ref) async => const ShopSettings(shippingFlatCents: 600),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/screen',
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Scaffold(body: Text('Inicio')),
              ),
              GoRoute(
                path: '/screen',
                builder: (_, _) =>
                    Scaffold(body: SingleChildScrollView(child: screen)),
              ),
              GoRoute(
                path: '/orders/:id',
                builder: (_, _) => Scaffold(
                  // Like the shop's header: something keeps the profile alive.
                  body: Consumer(
                    builder: (_, ref, _) => Text(
                      'Pedido ${ref.watch(profileProvider).value?.marketingOptIn}',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  test('a profile without the field has not accepted', () {
    expect(Profile.fromJson(_me()).marketingOptIn, isFalse);
    expect(Profile.fromJson(_me(optIn: false)).marketingOptIn, isFalse);
    expect(Profile.fromJson(_me(optIn: true)).marketingOptIn, isTrue);
    expect(
      Profile.fromJson({..._me(), 'marketing_opt_in': null}).marketingOptIn,
      isFalse,
    );
  });

  group('the checkbox', () {
    late List<bool> changes;

    Future<void> pumpField(
      WidgetTester tester, {
      double width = 400,
      double textScale = 1,
      bool busy = false,
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      changes = [];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MarketingConsentField(
                value: false,
                busy: busy,
                onChanged: changes.add,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the approved text', (tester) async {
      await pumpField(tester);
      expect(
        find.text(
          'Quiero recibir novedades y ofertas de Doña Galleta por email. '
          'Puedo darme de baja cuando quiera.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the whole text ticks it; the link only opens the policy', (
      tester,
    ) async {
      final opened = <Uri>[];
      final saved = urlOpener;
      urlOpener =
          (url, {webOnlyWindowName, mode = LaunchMode.platformDefault}) async {
            opened.add(url);
            return true;
          };
      addTearDown(() => urlOpener = saved);
      await pumpField(tester);

      await tester.tap(find.text(marketingConsentText));
      expect(changes, [true]);
      expect(opened, isEmpty);

      await tester.tap(find.text('Política de privacidad'));
      expect(changes, [true]);
      expect(opened.single.path, '/privacidad');
    });

    testWidgets('has its own semantics, apart from the link', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpField(tester);
      expect(
        tester.getSemantics(find.text(marketingConsentText)),
        isSemantics(
          label: marketingConsentText,
          hasCheckedState: true,
          isChecked: false,
          isLink: false,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('^Política de privacidad')),
        ),
        isSemantics(
          label: 'Política de privacidad (se abre en una pestaña nueva)',
          isLink: true,
          hasCheckedState: false,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('works with the keyboard', (tester) async {
      await pumpField(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(changes, [true]);
      // The link is the next stop.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.descendant(
          of: find.byWidget(focused.widget),
          matching: find.text('Política de privacidad'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('does nothing while saving', (tester) async {
      await pumpField(tester, busy: true);
      await tester.tap(find.text(marketingConsentText));
      expect(changes, isEmpty);
    });

    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('fits a 320 px screen with text at x$scale', (tester) async {
        await pumpField(tester, width: 320, textScale: scale);
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.text('Política de privacidad')).right,
          lessThanOrEqualTo(320),
        );
        // The checkbox is level with the first line of the text.
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.text(marketingConsentText),
            matching: find.byType(RichText),
          ),
        );
        final line = text.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        );
        expect(
          tester.getCenter(find.byType(Checkbox)).dy,
          closeTo(text.localToGlobal(line.first.toRect().center).dy, 3),
        );
      });
    }
  });

  group('the question', () {
    late List<bool> changes;
    late GlobalKey<FormState> form;

    Future<void> pumpQuestion(
      WidgetTester tester, {
      Size size = const Size(400, 1600),
      double textScale = 1,
      double above = 0,
      bool busy = false,
      bool reduceMotion = false,
      String? detail,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      changes = [];
      form = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Form(
                key: form,
                child: Column(
                  children: [
                    SizedBox(height: above),
                    MarketingQuestionField(
                      busy: busy,
                      detail: detail,
                      onChanged: changes.add,
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the approved texts', (tester) async {
      await pumpQuestion(tester);
      expect(
        find.text(
          '¿Quieres recibir novedades y ofertas de Doña Galleta por email? '
          'Puedes darte de baja cuando quieras.',
        ),
        findsOneWidget,
      );
      expect(find.text('Sí, quiero'), findsOneWidget);
      expect(find.text('No, gracias'), findsOneWidget);
      expect(find.text('Política de privacidad'), findsOneWidget);
    });

    testWidgets('is a radio group named by the question', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpQuestion(tester);
      Matcher radio(String label, {required bool checked}) => isSemantics(
        label: label,
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: checked,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
      );
      SemanticsNode node(String text) => tester.getSemantics(find.text(text));

      final group = tester.getSemantics(
        find.bySemanticsLabel(marketingQuestionText),
      );
      expect(group.role, SemanticsRole.radioGroup);
      expect(
        group,
        isSemantics(
          isRequired: true,
          validationResult: SemanticsValidationResult.none,
        ),
      );
      expect(node(marketingYesText).parent, group);
      expect(node('No, gracias').parent, group);
      expect(node(marketingYesText), radio(marketingYesText, checked: false));
      expect(node('No, gracias'), radio('No, gracias', checked: false));

      form.currentState!.validate();
      await tester.pump();
      // The form announces it, or the error itself where the form can't.
      for (final formAnnounces in [true, false]) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(supportsAnnounce: formAnnounces);
        await tester.pump();
        expect(
          node(_unanswered),
          isSemantics(label: _unanswered, isLiveRegion: !formAnnounces),
        );
      }
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      SemanticsValidationResult validation() => tester
          .getSemantics(find.bySemanticsLabel(marketingQuestionText))
          .validationResult;
      expect(validation(), SemanticsValidationResult.invalid);

      await tester.tap(find.text('No, gracias'));
      await tester.pumpAndSettle();
      expect(validation(), SemanticsValidationResult.none);
      expect(node(marketingYesText), radio(marketingYesText, checked: false));
      expect(node('No, gracias'), radio('No, gracias', checked: true));

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('its detail is read once, as part of the question', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpQuestion(tester, detail: _notice);
      expect(find.text(_notice), findsOneWidget);
      final group = find.bySemanticsLabel(RegExp(RegExp.escape(_notice)));
      expect(group, findsOneWidget);
      expect(
        tester.getSemantics(group),
        isSemantics(label: '$marketingQuestionText $_notice'),
      );
      expect(tester.getSemantics(group).role, SemanticsRole.radioGroup);
      semantics.dispose();
    });

    testWidgets('works with the keyboard', (tester) async {
      await pumpQuestion(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(changes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(changes, [true]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, [true, false]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(changes, [true, false, true]);
      // The group is a single stop: the link is next.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byWidget(
            FocusManager.instance.primaryFocus!.context!.widget,
          ),
          matching: find.text('Política de privacidad'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('does nothing while sending', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpQuestion(tester, busy: true);
      await tester.tap(find.text(marketingYesText));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(changes, isEmpty);
      expect(
        tester.getSemantics(find.text(marketingYesText)),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    });

    testWidgets('an error below the screen scrolls into view', (tester) async {
      await pumpQuestion(tester, size: const Size(400, 600), above: 800);
      expect(validateForm(form.currentState!), isFalse);
      await tester.pumpAndSettle();
      expect(find.text(_unanswered).hitTestable(), findsOneWidget);

      // From the question, Tab goes on to the answers without choosing one.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(changes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(changes, [true]);
      expect(find.text(_unanswered), findsNothing);
    });

    testWidgets('an error above the screen scrolls into view', (tester) async {
      await pumpQuestion(tester, size: const Size(400, 600));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      expect(validateForm(form.currentState!), isFalse);
      await tester.pumpAndSettle();
      expect(find.text(_unanswered).hitTestable(), findsOneWidget);
    });

    testWidgets('does not animate with reduced motion', (tester) async {
      await pumpQuestion(tester, reduceMotion: true);
      final animated = tester.widgetList<ImplicitlyAnimatedWidget>(
        find.descendant(
          of: find.byType(RadioGroup<bool>),
          matching: find.bySubtype<ImplicitlyAnimatedWidget>(),
        ),
      );
      expect(animated, isNotEmpty);
      expect(animated.map((w) => w.duration), everyElement(Duration.zero));
    });

    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('fits a 320 px screen with text at x$scale', (tester) async {
        await pumpQuestion(
          tester,
          size: const Size(320, 2000),
          textScale: scale,
          detail: _notice,
        );
        form.currentState!.validate();
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final text in [
          marketingQuestionText,
          _notice,
          marketingYesText,
          'No, gracias',
          _unanswered,
          'Política de privacidad',
        ]) {
          final rect = tester.getRect(find.text(text));
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(304));
        }
        // The same size for both answers.
        final yes = tester.getRect(find.byType(RawRadio<bool>).first);
        final no = tester.getRect(find.byType(RawRadio<bool>).last);
        expect(yes.size, no.size);
        expect(yes.overlaps(no), isFalse);
        expect(yes.height, greaterThanOrEqualTo(48));
      });
    }

    testWidgets('stacked answers are equal when only one wraps', (
      tester,
    ) async {
      var wrapped = false;
      for (var width = 320.0; width <= 600; width += 10) {
        await pumpQuestion(tester, size: Size(width, 2000), textScale: 3);
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(RawRadio<bool>).first),
          tester.getSize(find.byType(RawRadio<bool>).last),
        );
        wrapped |=
            tester.getSize(find.text(marketingYesText)).height !=
            tester.getSize(find.text('No, gracias')).height;
      }
      expect(wrapped, isTrue);
    });

    testWidgets('answers sit side by side only when they fit', (tester) async {
      bool sideBySide() =>
          tester.getTopLeft(find.text(marketingYesText)).dy ==
          tester.getTopLeft(find.text('No, gracias')).dy;
      await pumpQuestion(tester, size: const Size(600, 1600));
      expect(sideBySide(), isTrue);
      await pumpQuestion(tester, size: const Size(320, 1600), textScale: 2);
      expect(sideBySide(), isFalse);
    });
  });

  // The family is only used here: a loaded font stays for the whole file.
  testWidgets('answers are measured again when the font arrives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Late'),
        home: Scaffold(body: MarketingQuestionField(onChanged: (_) {})),
      ),
    );
    bool sideBySide() =>
        tester.getTopLeft(find.byType(RawRadio<bool>).first).dy ==
        tester.getTopLeft(find.byType(RawRadio<bool>).last).dy;
    // The test font is wider than any real one.
    expect(sideBySide(), isFalse);

    final roboto = File(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/Roboto-Regular.ttf',
    ).readAsBytesSync();
    await tester.runAsync(
      (FontLoader(
        'Late',
      )..addFont(Future.value(ByteData.sublistView(roboto)))).load,
    );
    await tester.pumpAndSettle();
    expect(sideBySide(), isTrue);
  });

  group('sign up', () {
    late Completer<http.Response>? pending;

    Future<void> pumpLogin(WidgetTester tester) {
      pending = null;
      return pumpScreen(
        tester,
        const LoginScreen(),
        (_) =>
            pending?.future ??
            _json({'session': null, 'confirmation_required': true}, 201),
        signedIn: false,
      );
    }

    Future<void> openSignUp(WidgetTester tester) async {
      await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
      await tester.pumpAndSettle();
    }

    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(field('Email'), 'ana@example.com');
      await tester.enterText(field('Contraseña'), 'secret1');
    }

    Future<void> submit(WidgetTester tester, String button) async {
      await tester.tap(find.widgetWithText(FilledButton, button));
      await tester.pumpAndSettle();
    }

    Object? sentOptIn() =>
        body(sent('POST', '/api/auth/signup').single)['marketing_opt_in'];

    testWidgets('asks instead of showing the checkbox', (tester) async {
      await pumpLogin(tester);
      expect(question, findsNothing);
      await openSignUp(tester);
      expect(question, findsOneWidget);
      expect(box, findsNothing);
      expect(answer(tester), isNull);
      expect(find.text(_unanswered), findsNothing);
      expect(find.textContaining('Opcional'), findsNothing);
    });

    testWidgets('needs an answer', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await fill(tester);
      await submit(tester, 'Crear cuenta');
      expect(find.text(_unanswered), findsOneWidget);
      expect(requests, isEmpty);

      await tester.tap(find.text('No, gracias'));
      await tester.pumpAndSettle();
      expect(find.text(_unanswered), findsNothing);
      expect(requests, isEmpty);
    });

    testWidgets('its error shows up with the other ones', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await submit(tester, 'Crear cuenta');
      expect(find.text('Email no válido'), findsOneWidget);
      expect(find.text('Mínimo 6 caracteres'), findsOneWidget);
      expect(find.text(_unanswered), findsOneWidget);
      expect(requests, isEmpty);
    });

    testWidgets('on a small screen the first error is the one in view', (
      tester,
    ) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      tester.view.physicalSize = const Size(320, 300);
      await tester.pumpAndSettle();
      Future<void> press() async {
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Crear cuenta'),
        );
        await tester.pumpAndSettle();
        await submit(tester, 'Crear cuenta');
      }

      await press();
      expect(find.text('Email no válido').hitTestable(), findsOneWidget);
      expect(field('Email').hitTestable(), findsOneWidget);

      await fill(tester);
      await tester.pumpAndSettle();
      await press();
      expect(find.text(_unanswered).hitTestable(), findsOneWidget);
    });

    testWidgets('"Sí" sends the acceptance', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await fill(tester);
      await tester.tap(find.text(marketingYesText));
      await submit(tester, 'Crear cuenta');
      expect(sentOptIn(), isTrue);
    });

    testWidgets('"No" creates the account without it', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await fill(tester);
      // The last answer is the one that counts.
      await tester.tap(find.text(marketingYesText));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No, gracias'));
      await submit(tester, 'Crear cuenta');
      expect(sentOptIn(), isFalse);
    });

    testWidgets('cannot change while the form is being sent', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await fill(tester);
      await tester.tap(find.text('No, gracias'));
      await tester.pumpAndSettle();
      pending = Completer();
      await submit(tester, 'Crear cuenta');
      await tester.tap(find.text(marketingYesText));
      await tester.pumpAndSettle();
      expect(answer(tester), isFalse);

      pending!.complete(_json({'error': 'Ya existe una cuenta'}, 409));
      await tester.pumpAndSettle();
      expect(answer(tester), isFalse);
      await tester.tap(find.text(marketingYesText));
      await tester.pumpAndSettle();
      expect(answer(tester), isTrue);
    });

    for (final (button, path) in [
      ('Crear cuenta', '/api/auth/signup'),
      ('Entrar', '/api/auth/login'),
    ]) {
      testWidgets('Enter while sending does not send "$button" twice', (
        tester,
      ) async {
        await pumpLogin(tester);
        if (button == 'Crear cuenta') {
          await openSignUp(tester);
          await tester.tap(find.text('No, gracias'));
        }
        await fill(tester);
        pending = Completer();
        for (var i = 0; i < 2; i++) {
          await tester.showKeyboard(field('Contraseña'));
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
        }
        expect(sent('POST', path), hasLength(1));

        // After a failure it can be sent again.
        pending!.complete(_json({'error': 'No se ha podido'}, 500));
        await tester.pumpAndSettle();
        await tester.showKeyboard(field('Contraseña'));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(sent('POST', path), hasLength(2));
      });
    }

    testWidgets('going back to sign in drops it', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await tester.tap(find.text(marketingYesText));
      await tester.tap(find.text('¿Ya tienes cuenta? Inicia sesión'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);

      await fill(tester);
      await submit(tester, 'Entrar');
      expect(body(sent('POST', '/api/auth/login').single), {
        'email': 'ana@example.com',
        'password': 'secret1',
      });

      await openSignUp(tester);
      expect(answer(tester), isNull);
      expect(find.text(_unanswered), findsNothing);
    });
  });

  group('checkout', () {
    /// Everything but the answer.
    Future<void> fill(WidgetTester tester) async {
      await tester.tap(find.text('Recogida en tienda').first);
      await tester.pumpAndSettle();
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) =>
        choose(tester, 'Realizar pedido');

    Future<void> pumpCheckout(
      WidgetTester tester, {
      Map<String, dynamic>? me,
      FutureOr<http.Response> Function()? order,
    }) => pumpScreen(
      tester,
      const CheckoutScreen(),
      (r) => r.url.path == '/api/me'
          ? _json(me ?? _me(optIn: false))
          : order?.call() ?? _json({'order': _order}, 201),
    );

    Map<String, dynamic> lastOrder() =>
        body(sent('POST', '/api/checkout').last);
    final noAcceptance = allOf(
      isNot(contains('marketing_opt_in')),
      isNot(contains('marketing_prompt')),
    );

    testWidgets('asks right under the email, with nothing chosen', (
      tester,
    ) async {
      await pumpCheckout(tester);
      expect(question, findsOneWidget);
      expect(box, findsNothing);
      expect(find.textContaining('Opcional'), findsNothing);
      expect(answer(tester), isNull);
      expect(find.text(_unanswered), findsNothing);
      expect(find.text(_notice), findsNothing);

      final top = tester.getTopLeft(question).dy;
      final email = tester.getBottomLeft(field('Email *')).dy;
      expect(top - email, inInclusiveRange(0, 16));
      expect(
        tester.getTopLeft(field('Teléfono')).dy,
        greaterThan(tester.getBottomLeft(question).dy),
      );
    });

    testWidgets('needs an answer to place the order', (tester) async {
      await pumpCheckout(tester);
      await fill(tester);
      await submit(tester);
      expect(find.text(_unanswered), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        'marketing question',
      );
      expect(sent('POST', '/api/checkout'), isEmpty);

      await choose(tester, 'No, gracias');
      expect(find.text(_unanswered), findsNothing);
      await submit(tester);
      expect(sent('POST', '/api/checkout'), hasLength(1));
    });

    testWidgets('"No" orders without the acceptance', (tester) async {
      await pumpCheckout(tester);
      await fill(tester);
      // The last answer is the one that counts.
      await choose(tester, marketingYesText);
      await choose(tester, 'No, gracias');
      await submit(tester);
      expect(find.text('Pedido false'), findsOneWidget);
      expect(lastOrder(), noAcceptance);
      expect(sent('GET', '/api/me'), hasLength(1));
    });

    testWidgets('"Sí" sends the acceptance and reloads the profile', (
      tester,
    ) async {
      var optedIn = false;
      await pumpScreen(tester, const CheckoutScreen(), (request) {
        if (request.url.path == '/api/me') return _json(_me(optIn: optedIn));
        optedIn = body(request)['marketing_opt_in'] == true;
        return _json({'order': _order}, 201);
      });
      await fill(tester);
      await choose(tester, marketingYesText);
      await submit(tester);
      expect(lastOrder()['marketing_opt_in'], isTrue);
      expect(lastOrder()['marketing_prompt'], 'question');
      expect(find.text('Pedido true'), findsOneWidget);
    });

    testWidgets('keeps the answer when the delivery method changes', (
      tester,
    ) async {
      await pumpCheckout(tester);
      await choose(tester, marketingYesText);
      await choose(tester, 'Recogida en tienda');
      expect(answer(tester), isTrue);
      await choose(tester, 'Envío a domicilio');
      expect(answer(tester), isTrue);
    });

    testWidgets('the answer is locked while sending and can change after a '
        'failed order', (tester) async {
      final pending = Completer<http.Response>();
      await pumpCheckout(tester, order: () => pending.future);
      await fill(tester);
      await choose(tester, marketingYesText);
      await tester.tap(find.text('Realizar pedido'));
      await tester.pump();
      await tester.tap(find.text('No, gracias'));
      await tester.pump();
      expect(answer(tester), isTrue);

      pending.complete(_json({'error': 'Sin stock'}, 409));
      await tester.pumpAndSettle();
      expect(answer(tester), isTrue);
      expect(lastOrder()['marketing_opt_in'], isTrue);

      await choose(tester, 'No, gracias');
      expect(answer(tester), isFalse);
      await submit(tester);
      expect(sent('POST', '/api/checkout'), hasLength(2));
      expect(lastOrder(), noAcceptance);
    });

    testWidgets('is asked when the API does not say', (tester) async {
      await pumpCheckout(tester, me: _me());
      expect(question, findsOneWidget);
    });

    testWidgets('is not asked to who already accepted', (tester) async {
      await pumpCheckout(tester, me: _me(optIn: true));
      expect(question, findsNothing);
      await fill(tester);
      await submit(tester);
      expect(lastOrder(), noAcceptance);
    });

    testWidgets('a failed profile neither asks nor holds the order', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (r) => r.url.path == '/api/me'
            ? _json({'error': 'down'}, 500)
            : _json({'order': _order}, 201),
      );
      expect(question, findsNothing);
      await fill(tester);
      await submit(tester);
      expect(lastOrder(), noAcceptance);
    });

    testWidgets('a slow profile neither holds the order nor pops in later', (
      tester,
    ) async {
      final me = Completer<http.Response>();
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (r) =>
            r.url.path == '/api/me' ? me.future : _json({'order': _order}, 201),
        settle: false,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Realizar pedido'), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Realizar pedido'), findsOneWidget);
      final before = tester.getTopLeft(find.text('Realizar pedido'));

      me.complete(_json(_me(optIn: false)));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(tester.getTopLeft(find.text('Realizar pedido')), before);

      await fill(tester);
      await submit(tester);
      expect(lastOrder(), noAcceptance);
    });

    group('the notice of the account address', () {
      Future<void> type(WidgetTester tester, String email) async {
        await tester.enterText(field('Email *'), email);
        await tester.pumpAndSettle();
      }

      Future<void> leave(WidgetTester tester) async {
        await tester.showKeyboard(field('Teléfono'));
        await tester.pumpAndSettle();
      }

      testWidgets('waits for the customer to leave the email', (tester) async {
        await pumpCheckout(tester);
        final phone = tester.getTopLeft(field('Teléfono'));
        for (final email in ['', 't', 'trabajo@example.com']) {
          await type(tester, email);
          expect(find.text(_notice), findsNothing);
          expect(tester.getTopLeft(field('Teléfono')), phone);
        }
        await leave(tester);
        expect(find.text(_notice), findsOneWidget);

        await type(tester, ' Ana@Example.com ');
        expect(find.text(_notice), findsOneWidget);
        await leave(tester);
        expect(find.text(_notice), findsNothing);

        // Without one there is nothing to compare.
        await type(tester, '');
        await leave(tester);
        expect(find.text(_notice), findsNothing);
      });

      testWidgets('follows an autofill that never focuses the email', (
        tester,
      ) async {
        await pumpCheckout(tester);
        await tester.showKeyboard(field('Nombre y apellidos *'));
        tester.widget<TextFormField>(field('Email *')).controller!.text =
            'trabajo@example.com';
        await tester.pumpAndSettle();
        expect(find.text(_notice), findsOneWidget);
      });

      testWidgets('is there from the start when the profile has another', (
        tester,
      ) async {
        await pumpCheckout(
          tester,
          me: _me(optIn: false, email: 'nueva@example.com'),
        );
        expect(
          find.textContaining(
            'Si eliges Sí, las recibirás en nueva@example.com',
          ),
          findsOneWidget,
        );
      });

      // A mouse, or any tap on the web, takes the focus away on the way down;
      // a touch in the Android app doesn't.
      for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
        testWidgets('shows on answering from the email with a ${kind.name}, '
            'without missing the tap', (tester) async {
          await pumpCheckout(tester);
          await type(tester, 'trabajo@example.com');
          final press = await tester.startGesture(
            tester.getCenter(find.text(marketingYesText)),
            kind: kind,
          );
          await tester.pump(const Duration(milliseconds: 80));
          await press.up();
          await tester.pumpAndSettle();
          expect(answer(tester), isTrue);
          expect(find.text(_notice), findsOneWidget);
        });
      }

      testWidgets('does not move the answers, so a double tap on "No" is '
          'never a "Sí"', (tester) async {
        await pumpCheckout(tester);
        // Narrow enough for one answer to go above the other.
        tester.view.physicalSize = const Size(320, 2400);
        await tester.pumpAndSettle();
        await type(tester, 'trabajo@example.com');
        final yes = tester.getRect(find.byType(RawRadio<bool>).first);
        final no = tester.getRect(find.byType(RawRadio<bool>).last);
        expect(no.top, greaterThanOrEqualTo(yes.bottom));

        for (var tap = 0; tap < 2; tap++) {
          await tester.tapAt(no.center);
          await tester.pump(const Duration(milliseconds: 80));
          expect(answer(tester), isFalse);
        }
        await tester.pumpAndSettle();
        expect(find.text(_notice), findsOneWidget);
        expect(tester.getRect(find.byType(RawRadio<bool>).first), yes);
        expect(tester.getRect(find.byType(RawRadio<bool>).last), no);
      });
    });
  });

  group('Mi perfil', () {
    testWidgets('turns it on and off, sending nothing else', (tester) async {
      var optedIn = false;
      await pumpScreen(tester, const ProfileScreen(), (request) {
        if (request.method == 'PATCH') {
          optedIn = body(request)['marketing_opt_in'] as bool;
        }
        return _json(_me(optIn: optedIn));
      });
      expect(ticked(tester), isFalse);
      expect(
        find.text('Ahora no recibes novedades ni ofertas por email.'),
        findsOneWidget,
      );

      await tester.tap(find.text(marketingConsentText));
      await tester.pumpAndSettle();
      expect(body(sent('PATCH', '/api/me').last), {'marketing_opt_in': true});
      expect(ticked(tester), isTrue);
      expect(
        find.text('Recibirás nuestras novedades y ofertas por email.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Ahora las recibes en ana@example.com.'),
        findsOneWidget,
      );

      await tester.tap(find.text(marketingConsentText));
      await tester.pumpAndSettle();
      expect(body(sent('PATCH', '/api/me').last), {'marketing_opt_in': false});
      expect(ticked(tester), isFalse);
      expect(
        find.text('Ya no recibirás novedades ni ofertas por email.'),
        findsOneWidget,
      );
    });

    testWidgets('an error puts it back; one request at a time', (tester) async {
      final answer = Completer<http.Response>();
      await pumpScreen(
        tester,
        const ProfileScreen(),
        (r) => r.method == 'PATCH' ? answer.future : _json(_me(optIn: true)),
      );
      expect(ticked(tester), isTrue);

      await tester.tap(find.text(marketingConsentText));
      await tester.pump();
      expect(ticked(tester), isFalse);
      expect(tester.widget<MarketingConsentField>(box).busy, isTrue);
      // Not saved yet: they still get them.
      expect(find.textContaining('Ahora las recibes'), findsOneWidget);
      await tester.tap(find.text(marketingConsentText));
      await tester.pump();
      expect(sent('PATCH', '/api/me'), hasLength(1));

      answer.complete(_json({'error': 'No se ha podido guardar'}, 500));
      await tester.pumpAndSettle();
      expect(ticked(tester), isTrue);
      expect(tester.widget<MarketingConsentField>(box).busy, isFalse);
      expect(find.text('No se ha podido guardar'), findsOneWidget);
    });

    testWidgets('saving the personal details leaves it alone', (tester) async {
      await pumpScreen(
        tester,
        const ProfileScreen(),
        (_) => _json(_me(optIn: true)),
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        body(sent('PATCH', '/api/me').single),
        isNot(contains('marketing_opt_in')),
      );
      expect(ticked(tester), isTrue);
    });
  });
}
