import 'dart:async';
import 'dart:convert';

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
import 'package:dona_galleta/widgets/marketing_consent.dart';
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
                note: 'Opcional',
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

  group('sign up', () {
    Future<void> pumpLogin(WidgetTester tester) => pumpScreen(
      tester,
      const LoginScreen(),
      (_) => _json({'session': null, 'confirmation_required': true}, 201),
      signedIn: false,
    );

    Future<void> openSignUp(WidgetTester tester) async {
      await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester, String button) async {
      await tester.enterText(field('Email'), 'ana@example.com');
      await tester.enterText(field('Contraseña'), 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, button));
      await tester.pumpAndSettle();
    }

    testWidgets('is not ticked, and not needed', (tester) async {
      await pumpLogin(tester);
      expect(box, findsNothing);
      await openSignUp(tester);
      expect(ticked(tester), isFalse);

      await submit(tester, 'Crear cuenta');
      expect(
        body(sent('POST', '/api/auth/signup').single)['marketing_opt_in'],
        isFalse,
      );
    });

    testWidgets('sends the acceptance', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await tester.tap(find.text(marketingConsentText));
      await tester.pumpAndSettle();
      expect(ticked(tester), isTrue);

      await submit(tester, 'Crear cuenta');
      expect(
        body(sent('POST', '/api/auth/signup').single)['marketing_opt_in'],
        isTrue,
      );
    });

    testWidgets('going back to sign in drops it', (tester) async {
      await pumpLogin(tester);
      await openSignUp(tester);
      await tester.tap(find.text(marketingConsentText));
      await tester.tap(find.text('¿Ya tienes cuenta? Inicia sesión'));
      await tester.pumpAndSettle();
      expect(box, findsNothing);

      await submit(tester, 'Entrar');
      expect(body(sent('POST', '/api/auth/login').single), {
        'email': 'ana@example.com',
        'password': 'secret1',
      });

      await openSignUp(tester);
      expect(ticked(tester), isFalse);
    });
  });

  group('checkout', () {
    Future<void> placeOrder(WidgetTester tester) async {
      await tester.tap(find.text('Recogida en tienda').first);
      await tester.pumpAndSettle();
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await tester.tap(find.text('Realizar pedido'));
      await tester.pumpAndSettle();
    }

    testWidgets('is not ticked, and the order goes through without it', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (r) => r.url.path == '/api/me'
            ? _json(_me(optIn: false))
            : _json({'order': _order}, 201),
      );
      expect(ticked(tester), isFalse);
      expect(find.textContaining('el email de tu cuenta'), findsNothing);

      await placeOrder(tester);
      expect(find.text('Pedido false'), findsOneWidget);
      expect(
        body(sent('POST', '/api/checkout').single),
        isNot(contains('marketing_opt_in')),
      );
      expect(sent('GET', '/api/me'), hasLength(1));
    });

    testWidgets('sends the acceptance and reloads the profile', (tester) async {
      var optedIn = false;
      await pumpScreen(tester, const CheckoutScreen(), (request) {
        if (request.url.path == '/api/me') return _json(_me(optIn: optedIn));
        optedIn = body(request)['marketing_opt_in'] == true;
        return _json({'order': _order}, 201);
      });
      await tester.tap(find.text(marketingConsentText));
      await tester.pumpAndSettle();

      await placeOrder(tester);
      expect(
        body(sent('POST', '/api/checkout').single)['marketing_opt_in'],
        isTrue,
      );
      expect(find.text('Pedido true'), findsOneWidget);
    });

    testWidgets('cannot change while the order is being sent', (tester) async {
      final answer = Completer<http.Response>();
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (r) =>
            r.url.path == '/api/me' ? _json(_me(optIn: false)) : answer.future,
      );
      await tester.tap(find.text('Recogida en tienda').first);
      await tester.pumpAndSettle();
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await tester.tap(find.text('Realizar pedido'));
      await tester.pump();
      await tester.tap(find.text(marketingConsentText));
      await tester.pump();
      expect(ticked(tester), isFalse);

      answer.complete(_json({'error': 'Sin stock'}, 409));
      await tester.pumpAndSettle();
      await tester.tap(find.text(marketingConsentText));
      await tester.pumpAndSettle();
      expect(ticked(tester), isTrue);
    });

    testWidgets('is offered when the API does not say', (tester) async {
      await pumpScreen(tester, const CheckoutScreen(), (_) => _json(_me()));
      expect(ticked(tester), isFalse);
    });

    testWidgets('is not shown to who already accepted', (tester) async {
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (_) => _json(_me(optIn: true)),
      );
      expect(find.text('Realizar pedido'), findsOneWidget);
      expect(box, findsNothing);
    });

    testWidgets('is not shown when the profile fails', (tester) async {
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (_) => _json({'error': 'down'}, 500),
      );
      expect(find.text('Realizar pedido'), findsOneWidget);
      expect(box, findsNothing);
    });

    testWidgets('a slow profile neither holds the order nor pops in later', (
      tester,
    ) async {
      final me = Completer<http.Response>();
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (_) => me.future,
        settle: false,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Realizar pedido'), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Realizar pedido'), findsOneWidget);
      final before = tester.getTopLeft(find.text('Realizar pedido'));

      me.complete(_json(_me(optIn: false)));
      await tester.pumpAndSettle();
      expect(box, findsNothing);
      expect(tester.getTopLeft(find.text('Realizar pedido')), before);
    });

    testWidgets('says which address it is for when the order has another', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const CheckoutScreen(),
        (_) => _json(_me(optIn: false)),
      );
      final helper = find.text(
        'Las recibirás en ana@example.com, el email de tu cuenta, no en el '
        'de este pedido.',
      );
      await tester.enterText(field('Email *'), 'trabajo@example.com');
      await tester.pumpAndSettle();
      expect(helper, findsOneWidget);

      await tester.enterText(field('Email *'), ' Ana@Example.com ');
      await tester.pumpAndSettle();
      expect(helper, findsNothing);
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
