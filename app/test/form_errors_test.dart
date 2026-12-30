import 'dart:async';
import 'dart:convert';

import 'package:dona_galleta/core/auth.dart';
import 'package:dona_galleta/core/theme.dart';
import 'package:dona_galleta/features/auth/login_screen.dart';
import 'package:dona_galleta/features/auth/reset_password_screen.dart';
import 'package:dona_galleta/features/checkout/checkout_screen.dart';
import 'package:dona_galleta/features/profile/profile_screen.dart';
import 'package:dona_galleta/models/cart.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/api_client.dart';
import 'package:dona_galleta/repositories/cart_repository.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

void main() {
  late List<http.Request> requests;

  /// While set, whatever a form sends waits for it.
  Completer<http.Response>? pending;
  setUp(() => pending = null);

  /// Opens [screen] with the API answering the customer's profile, except to
  /// delete the account, which fails.
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 420),
    double textScale = 1,
    bool announces = false,
    bool reduceMotion = false,
    bool optedIn = true,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    requests = [];
    final api = ApiClient(
      baseUrl: 'https://shop.test',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method != 'GET' && pending != null) return pending!.future;
        return request.method == 'DELETE'
            ? http.Response('{"error": "Wrong password"}', 400)
            : http.Response(
                jsonEncode({
                  'id': 'u1',
                  'email': 'ana@example.com',
                  'full_name': 'Ana',
                  'marketing_opt_in': optedIn,
                }),
                200,
              );
      }),
    );
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authApiClientProvider.overrideWithValue(api),
          apiClientProvider.overrideWithValue(api),
          currentUserProvider.overrideWithValue(
            const AuthUser(id: 'u1', email: 'ana@example.com'),
          ),
          cartProvider.overrideWith(_FixedCart.new),
          shopSettingsProvider.overrideWith(
            (ref) async => const ShopSettings(shippingFlatCents: 600),
          ),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              supportsAnnounce: announces,
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: Scaffold(body: SingleChildScrollView(child: screen)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextField));

  Future<void> press(WidgetTester tester, Finder button) async {
    // Typing scrolls to the cursor: once that ends.
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Finder filled(String text) => find.widgetWithText(FilledButton, text);

  /// The cursor is in the [label] field, seen whole with its [error].
  void expectAt(WidgetTester tester, String label, String error) {
    final target = field(label);
    final editable = tester.widget<EditableText>(
      find.descendant(of: target, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasPrimaryFocus, isTrue, reason: label);
    final text = find.descendant(of: target, matching: find.text(error));
    expect(text.hitTestable(), findsOneWidget);
    final screen = Offset.zero & tester.view.physicalSize;
    final area = tester.getRect(target);
    expect(area.top, greaterThanOrEqualTo(screen.top));
    expect(area.bottom, lessThanOrEqualTo(screen.bottom + 0.01));
  }

  group('the theme', () {
    double contrast(Color a, Color b) {
      final [dark, light] = [a.computeLuminance(), b.computeLuminance()]
        ..sort();
      return (light + 0.05) / (dark + 0.05);
    }

    test('errors can be read on every background', () {
      for (final background in [
        AppColors.sage,
        AppColors.sageLight,
        AppColors.surface,
      ]) {
        expect(contrast(AppColors.error, background), greaterThan(4.5));
      }
    });

    testWidgets('an invalid field is garnet all over', (tester) async {
      final theme = AppTheme.light();
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: TextField(
              focusNode: focus,
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Email',
                errorText: 'Email no válido',
                suffixIcon: Icon(Icons.close),
              ),
            ),
          ),
        ),
      );
      Color? colorOf(String text) => tester
          .renderObject<RenderParagraph>(find.text(text))
          .text
          .style!
          .color;
      void expectGarnet() {
        expect(colorOf('Email no válido'), AppColors.error);
        expect(colorOf('Email'), AppColors.error);
        expect(
          IconTheme.of(tester.element(find.byIcon(Icons.close))).color,
          AppColors.error,
        );
      }

      expectGarnet();
      focus.requestFocus();
      await tester.pumpAndSettle();
      expectGarnet();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).cursorColor,
        AppColors.error,
      );

      final style = theme.inputDecorationTheme;
      expect(style.errorBorder!.borderSide.color, AppColors.error);
      expect(style.focusedErrorBorder!.borderSide.color, AppColors.error);
      expect(
        style.focusedErrorBorder!.borderSide.width,
        greaterThan(style.errorBorder!.borderSide.width),
      );
    });

    testWidgets('fields without errors keep their colours', (tester) async {
      final theme = AppTheme.light();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: TextField(
              decoration: InputDecoration(
                labelText: 'Email',
                suffixIcon: Icon(Icons.close),
              ),
            ),
          ),
        ),
      );
      final color = theme.colorScheme.onSurfaceVariant;
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('Email'))
            .text
            .style!
            .color,
        color,
      );
      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.close))).color,
        color,
      );
    });
  });

  group('at 320 px with text at x3, errors are not cut in', () {
    void expectWhole(WidgetTester tester, String error) {
      final texts = find.text(error);
      expect(texts, findsWidgets);
      for (final element in texts.evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse, reason: error);
      }
    }

    const size = Size(320, 6000);

    testWidgets('sign up', (tester) async {
      await pump(
        tester,
        const LoginScreen(),
        size: size,
        textScale: 3,
        theme: AppTheme.light(),
      );
      await press(tester, find.text('¿No tienes cuenta? Regístrate'));
      await press(tester, filled('Crear cuenta'));
      expect(tester.takeException(), isNull);
      expectWhole(tester, 'Email no válido');
      expectWhole(tester, 'Mínimo 6 caracteres');
      final error = tester.getSize(find.text('Mínimo 6 caracteres'));
      expect(error.height, greaterThan(2 * 12 * 3));
    });

    testWidgets('checkout', (tester) async {
      await pump(
        tester,
        const CheckoutScreen(),
        size: size,
        textScale: 3,
        theme: AppTheme.light(),
      );
      // The coupon button and the totals, below, are too wide at this size
      // (more so with the test font). They have no errors to wrap.
      tester.takeException();
      await tester.enterText(field('Código postal *'), '99999');
      await press(tester, filled('Realizar pedido'));
      expect(tester.takeException(), isNull);
      expectWhole(tester, 'Código postal no válido');
      expectWhole(tester, 'Obligatorio');
    });

    testWidgets('account deletion, which scrolls to it', (tester) async {
      await pump(
        tester,
        const ProfileScreen(),
        size: const Size(320, 640),
        textScale: 3,
        theme: AppTheme.light(),
      );
      await press(tester, find.text('Eliminar mi cuenta'));
      await tester.enterText(field('Contraseña'), 'secret');
      await press(tester, filled('Eliminar'));
      expect(tester.takeException(), isNull);
      expectWhole(tester, 'Wrong password');
      expect(find.text('Wrong password').hitTestable(), findsOneWidget);
    });
  });

  group('submitting goes to the first error in', () {
    testWidgets('sign in', (tester) async {
      await pump(tester, const LoginScreen());
      await press(tester, filled('Entrar'));
      expectAt(tester, 'Email', 'Email no válido');

      await tester.enterText(field('Email'), 'ana@example.com');
      await press(tester, filled('Entrar'));
      expectAt(tester, 'Contraseña', 'Mínimo 6 caracteres');
    });

    testWidgets('sign in, sent with Enter', (tester) async {
      await pump(tester, const LoginScreen());
      await tester.enterText(field('Email'), 'ana@example.com');
      await tester.showKeyboard(field('Contraseña'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expectAt(tester, 'Contraseña', 'Mínimo 6 caracteres');
    });

    testWidgets('sign up', (tester) async {
      await pump(tester, const LoginScreen());
      // What was wrong before switching stays with its field.
      await press(tester, filled('Entrar'));
      await press(tester, find.text('¿No tienes cuenta? Regístrate'));
      expect(
        find.descendant(
          of: field('Nombre'),
          matching: find.text('Email no válido'),
        ),
        findsNothing,
      );

      await press(tester, filled('Crear cuenta'));
      expectAt(tester, 'Email', 'Email no válido');

      await tester.enterText(field('Email'), 'ana@example.com');
      await tester.enterText(field('Contraseña'), 'secret1');
      await press(tester, filled('Crear cuenta'));
      expect(
        find.text('Elige Sí o No para continuar').hitTestable(),
        findsOneWidget,
      );
      // The question, not one of its answers.
      final focus = FocusManager.instance.primaryFocus!;
      expect(focus.debugLabel, 'marketing question');
      expect(
        tester
            .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
            .groupValue,
        isNull,
      );
    });

    testWidgets('password reset', (tester) async {
      await pump(tester, const ResetPasswordScreen());
      await press(tester, filled('Guardar contraseña'));
      expectAt(tester, 'Nueva contraseña', 'Mínimo 6 caracteres');

      await tester.enterText(field('Nueva contraseña'), 'galletas');
      await press(tester, filled('Guardar contraseña'));
      expectAt(
        tester,
        'Repite la nueva contraseña',
        'Las contraseñas no coinciden',
      );
    });

    testWidgets('checkout', (tester) async {
      await pump(tester, const CheckoutScreen());
      await press(tester, filled('Realizar pedido'));
      expectAt(tester, 'Nombre y apellidos *', 'Obligatorio');
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('checkout, with the address added later', (tester) async {
      await pump(tester, const CheckoutScreen());
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await press(tester, find.text('Recogida en tienda').first);
      await press(tester, find.text('Envío a domicilio'));
      for (final (label, value) in [
        ('Dirección *', 'Calle Mayor 1'),
        ('Código postal *', '28010'),
        ('Ciudad *', null),
      ]) {
        await press(tester, filled('Realizar pedido'));
        expectAt(tester, label, 'Obligatorio');
        if (value != null) await tester.enterText(field(label), value);
      }

      // Now one above them, which was there before.
      await tester.enterText(field('Email *'), '');
      await press(tester, filled('Realizar pedido'));
      expectAt(tester, 'Email *', 'Obligatorio');
    });

    testWidgets('checkout, with the marketing question in its place', (
      tester,
    ) async {
      await pump(tester, const CheckoutScreen(), optedIn: false);
      // The address is the newest: the question still goes before it.
      await press(tester, find.text('Recogida en tienda').first);
      await press(tester, find.text('Envío a domicilio'));
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await tester.enterText(field('Email *'), '');
      await press(tester, filled('Realizar pedido'));
      expectAt(tester, 'Email *', 'Obligatorio');

      // With another address, so its notice makes the question taller.
      await tester.enterText(field('Email *'), 'trabajo@example.com');
      await press(tester, filled('Realizar pedido'));
      expect(
        find.text('Elige Sí o No para continuar').hitTestable(),
        findsOneWidget,
      );
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        'marketing question',
      );

      await press(tester, find.text('No, gracias'));
      await press(tester, filled('Realizar pedido'));
      expectAt(tester, 'Dirección *', 'Obligatorio');
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('checkout: an address error does not move to the notes', (
      tester,
    ) async {
      await pump(tester, const CheckoutScreen());
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await press(tester, filled('Realizar pedido'));
      expect(find.text('Obligatorio'), findsNWidgets(3));
      await press(tester, find.text('Recogida en tienda').first);
      expect(find.text('Obligatorio'), findsNothing);
    });

    testWidgets('personal details', (tester) async {
      await pump(tester, const ProfileScreen());
      await tester.enterText(field('Nombre'), '');
      await tester.enterText(field('Teléfono'), 'abc');
      await press(tester, filled('Guardar'));
      expectAt(tester, 'Nombre', 'Escribe tu nombre');
    });

    testWidgets('the date of birth, without opening its lists', (tester) async {
      await pump(tester, const ProfileScreen(), size: const Size(390, 700));
      Finder list(String label) =>
          find.widgetWithText(DropdownButtonFormField<int>, label);
      Future<void> choose(String label, String value) async {
        await press(tester, list(label));
        await tester.tap(find.text(value).last);
        await tester.pumpAndSettle();
      }

      // February rebuilds the list of days, which becomes the newest field.
      await choose('Mes', 'febrero');
      await press(tester, filled('Guardar'));
      expect(find.text('Falta').hitTestable(), findsNWidgets(2));
      expect(find.byType(DropdownMenuItem<int>).hitTestable(), findsOneWidget);
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        focused.findAncestorWidgetOfExactType<DropdownButtonFormField<int>>(),
        tester.widget(list('Día')),
      );
    });

    testWidgets('password change', (tester) async {
      await pump(tester, const ProfileScreen());
      await press(tester, filled('Cambiar contraseña'));
      expectAt(tester, 'Contraseña actual', 'Escribe tu contraseña actual');
    });

    testWidgets('account deletion, when the API refuses', (tester) async {
      await pump(
        tester,
        const ProfileScreen(),
        size: const Size(390, 700),
        announces: true,
      );
      await press(tester, find.text('Eliminar mi cuenta'));
      await tester.enterText(field('Contraseña'), 'secret');
      await tester.pump();
      tester.takeAnnouncements();
      await tester.tap(filled('Eliminar'));
      await tester.pumpAndSettle();
      expectAt(tester, 'Contraseña', 'Wrong password');
      expect(tester.takeAnnouncements().map((a) => a.message), [
        'Wrong password',
      ]);

      // It can be tried again.
      await tester.tap(filled('Eliminar'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), hasLength(2));
    });
  });

  testWidgets('only the first error is announced, once', (tester) async {
    await pump(tester, const LoginScreen(), announces: true);
    await press(tester, filled('Entrar'));
    expect(tester.takeAnnouncements().map((a) => a.message), [
      'Email no válido',
    ]);
  });

  testWidgets('with reduced motion it gets there at once', (tester) async {
    await pump(tester, const CheckoutScreen(), reduceMotion: true);
    final button = filled('Realizar pedido');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final arrived = position.pixels;
    await tester.pumpAndSettle();
    expect(position.pixels, arrived);
    expectAt(tester, 'Nombre y apellidos *', 'Obligatorio');
  });

  testWidgets('the floating label is seen too, and typing does not scroll', (
    tester,
  ) async {
    await pump(tester, const CheckoutScreen());
    await press(tester, filled('Realizar pedido'));
    final name = field('Nombre y apellidos *');
    final top = tester.getTopLeft(name).dy;
    // Half of the label is above the field.
    expect(top, greaterThanOrEqualTo(8));
    await tester.enterText(name, 'Eva');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(name).dy, top);
  });

  testWidgets(
    'on a phone the error is left above the keyboard',
    (tester) async {
      await pump(tester, const CheckoutScreen(), size: const Size(390, 800));
      await press(tester, filled('Realizar pedido'));
      expectAt(tester, 'Nombre y apellidos *', 'Obligatorio');
      expect(
        tester.getBottomLeft(field('Nombre y apellidos *')).dy,
        lessThan(400),
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  group('postal code and city', () {
    /// About as wide as Raleway: the test font is twice that.
    final theme = ThemeData(
      textTheme: const TextTheme(
        bodySmall: TextStyle(fontSize: 12, letterSpacing: -6),
        bodyLarge: TextStyle(fontSize: 16, letterSpacing: -8),
      ),
    );
    Rect rect(WidgetTester tester, String label) =>
        tester.getRect(field(label));
    void expectSideBySide(WidgetTester tester, {required bool isTrue}) {
      final postalCode = rect(tester, 'Código postal *');
      final city = rect(tester, 'Ciudad *');
      if (isTrue) {
        expect(city.top, postalCode.top);
        expect(city.left, closeTo(postalCode.right + 12, 0.01));
      } else {
        expect(city.top, greaterThanOrEqualTo(postalCode.bottom));
        expect(city.left, postalCode.left);
        expect(city.width, postalCode.width);
      }
    }

    for (final (width, scale, sideBySide) in [
      (320.0, 1.0, true),
      (390.0, 1.0, true),
      (320.0, 3.0, false),
      (390.0, 3.0, false),
      (900.0, 2.0, true),
    ]) {
      testWidgets(
        'are ${sideBySide ? 'side by side' : 'stacked'} at $width px x$scale',
        (tester) async {
          await pump(
            tester,
            const CheckoutScreen(),
            size: Size(width, 6000),
            textScale: scale,
            theme: theme,
          );
          tester.takeException(); // The totals, at the largest text.
          expectSideBySide(tester, isTrue: sideBySide);
          // Level with only one of them wrapping its error, too.
          await tester.enterText(field('Código postal *'), '99999');
          await press(tester, filled('Realizar pedido'));
          expectSideBySide(tester, isTrue: sideBySide);
        },
      );
    }

    testWidgets('keep text, errors and focus when the layout changes', (
      tester,
    ) async {
      Future<void> resize(double width) async {
        tester.view.physicalSize = Size(width, 6000);
        await tester.pumpAndSettle();
        tester.takeException();
      }

      await pump(
        tester,
        const CheckoutScreen(),
        size: const Size(900, 6000),
        textScale: 2,
        theme: theme,
      );
      await tester.enterText(field('Código postal *'), '99999');
      await press(tester, filled('Realizar pedido'));
      await tester.showKeyboard(field('Código postal *'));
      await tester.pumpAndSettle();
      for (final (width, sideBySide) in [(320.0, false), (900.0, true)]) {
        await resize(width);
        expectSideBySide(tester, isTrue: sideBySide);
        expect(find.text('99999'), findsOneWidget);
        expect(find.text('Código postal no válido'), findsOneWidget);
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: field('Código postal *'),
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasPrimaryFocus,
          isTrue,
        );
      }
      await resize(320);
      FocusManager.instance.primaryFocus!.nextFocus();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: field('Ciudad *'),
                matching: find.byType(EditableText),
              ),
            )
            .focusNode
            .hasPrimaryFocus,
        isTrue,
      );
    });
  });

  group('a second go while sending is ignored in', () {
    const tall = Size(800, 2400);

    /// Presses Enter in [label] twice. The API doesn't answer in between.
    Future<void> enterTwice(WidgetTester tester, String label) async {
      pending = Completer();
      for (var i = 0; i < 2; i++) {
        await tester.showKeyboard(field(label));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    /// Taps before the button has had time to be drawn as disabled.
    Future<void> tapTwice(WidgetTester tester, Finder button) async {
      pending = Completer();
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> expectSentOnce(WidgetTester tester) async {
      expect(requests.where((r) => r.method != 'GET'), hasLength(1));
      pending!.complete(http.Response('{"error": "stop here"}', 500));
      await tester.pumpAndSettle();
    }

    testWidgets('password reset', (tester) async {
      await pump(tester, const ResetPasswordScreen(), size: tall);
      await tester.enterText(field('Nueva contraseña'), 'galletas');
      await tester.enterText(field('Repite la nueva contraseña'), 'galletas');
      await enterTwice(tester, 'Repite la nueva contraseña');
      await expectSentOnce(tester);
    });

    testWidgets('personal details', (tester) async {
      await pump(tester, const ProfileScreen(), size: tall);
      await enterTwice(tester, 'Teléfono');
      await expectSentOnce(tester);
    });

    testWidgets('password change', (tester) async {
      await pump(tester, const ProfileScreen(), size: tall);
      await tester.enterText(field('Contraseña actual'), 'secret1');
      await tester.enterText(field('Nueva contraseña'), 'galletas');
      await tester.enterText(field('Repite la nueva contraseña'), 'galletas');
      await enterTwice(tester, 'Repite la nueva contraseña');
      await expectSentOnce(tester);
    });

    testWidgets('account deletion', (tester) async {
      await pump(tester, const ProfileScreen(), size: tall);
      await press(tester, find.text('Eliminar mi cuenta'));
      await tester.enterText(field('Contraseña'), 'secret');
      await tester.pump();
      await enterTwice(tester, 'Contraseña');
      await expectSentOnce(tester);
    });

    testWidgets('the recovery link', (tester) async {
      await pump(tester, const ProfileScreen(), size: tall);
      await tapTwice(tester, find.text('Enviar enlace'));
      await expectSentOnce(tester);
    });

    testWidgets('the recovery link of sign in', (tester) async {
      await pump(tester, const LoginScreen(), size: tall);
      await tester.enterText(field('Email'), 'ana@example.com');
      await tester.pumpAndSettle();
      await tapTwice(tester, find.text('He olvidado mi contraseña'));
      await expectSentOnce(tester);
    });

    testWidgets('checkout', (tester) async {
      await pump(tester, const CheckoutScreen(), size: tall);
      await press(tester, find.text('Recogida en tienda').first);
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      await tester.pumpAndSettle();
      await tapTwice(tester, filled('Realizar pedido'));
      await expectSentOnce(tester);
    });

    testWidgets('the discount code', (tester) async {
      await pump(tester, const CheckoutScreen(), size: tall);
      await tester.enterText(field('Código de descuento'), 'NAVIDAD10');
      await enterTwice(tester, 'Código de descuento');
      await expectSentOnce(tester);
    });
  });

  group('while sending, the focus', () {
    bool focusIn(Finder finder) => find
        .descendant(
          of: finder,
          matching: find.byElementPredicate(
            (e) => e == FocusManager.instance.primaryFocus?.context,
          ),
          matchRoot: true,
        )
        .evaluate()
        .isNotEmpty;

    testWidgets('stays on the button, disabled, and goes on from it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const CheckoutScreen(), size: const Size(800, 2400));
      await press(tester, find.text('Recogida en tienda').first);
      await tester.enterText(field('Nombre y apellidos *'), 'Ana');
      final submit = find.byWidgetPredicate(
        (w) => w is SubmitButton && w.label == 'Realizar pedido',
      );
      final button = find.descendant(
        of: submit,
        matching: find.byType(FilledButton),
      );
      Focus.of(tester.element(find.text('Realizar pedido'))).requestFocus();
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(button),
        isSemantics(
          label: 'Realizar pedido',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          isFocused: true,
          hasTapAction: true,
        ),
      );

      final size = tester.getSize(button);
      pending = Completer();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 300));
      expect(focusIn(submit), isTrue);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      // The spinner takes the label's place, not more.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.getSize(button), size);
      expect(
        tester.getSemantics(button),
        isSemantics(
          label: 'Realizar pedido',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          isFocusable: true,
          isFocused: true,
          hasTapAction: false,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 300));
      expect(requests.where((r) => r.method == 'POST'), hasLength(1));

      // It failed: it can be sent again from there.
      pending!.complete(http.Response('{"error": "stop here"}', 500));
      await tester.pumpAndSettle();
      expect(focusIn(button), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'POST'), hasLength(2));
      semantics.dispose();
    });

    testWidgets('is not taken back from who moved on', (tester) async {
      await pump(tester, const ProfileScreen(), size: const Size(800, 2400));
      final submit = find.widgetWithText(SubmitButton, 'Guardar');
      Focus.of(tester.element(find.text('Guardar'))).requestFocus();
      await tester.pumpAndSettle();
      pending = Completer();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 300));
      expect(focusIn(submit), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 300));
      expect(focusIn(submit), isFalse);
      final next = FocusManager.instance.primaryFocus;
      pending!.complete(http.Response('{"error": "stop here"}', 500));
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, next);
      // One stop for Tab, sending or not.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(focusIn(find.widgetWithText(FilledButton, 'Guardar')), isTrue);
    });

    testWidgets('goes to the password when the account is not deleted', (
      tester,
    ) async {
      await pump(tester, const ProfileScreen(), size: const Size(800, 2400));
      await press(tester, find.text('Eliminar mi cuenta'));
      await tester.enterText(field('Contraseña'), 'secret');
      await tester.pump();
      final submit = find.widgetWithText(SubmitButton, 'Eliminar');
      Focus.of(tester.element(find.text('Eliminar'))).requestFocus();
      await tester.pumpAndSettle();
      pending = Completer();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 300));
      expect(focusIn(submit), isTrue);
      pending!.complete(http.Response('{"error": "Wrong password"}', 400));
      await tester.pumpAndSettle();
      expectAt(tester, 'Contraseña', 'Wrong password');
    });
  });
}
