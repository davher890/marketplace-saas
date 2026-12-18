import 'dart:convert';

import 'package:dona_galleta/core/auth.dart';
import 'package:dona_galleta/core/locale.dart';
import 'package:dona_galleta/core/money.dart';
import 'package:dona_galleta/core/rich_text.dart';
import 'package:dona_galleta/core/share.dart';
import 'package:dona_galleta/core/site_pages.dart';
import 'package:dona_galleta/features/catalog/product_screen.dart';
import 'package:dona_galleta/models/product.dart';
import 'package:dona_galleta/repositories/api_client.dart';
import 'package:dona_galleta/repositories/cart_repository.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:url_launcher/url_launcher.dart';

/// A product with stock tracking and a "Color del lazo" choice list.
Product _product({
  int? stock = 3,
  bool customizable = true,
  String? description,
}) => Product.fromJson({
  'id': 'p1',
  'name': 'Chupetero',
  'slug': 'chupetero',
  'description': ?description,
  'base_price_cents': 1200,
  'is_customizable': customizable,
  'customization_label': 'Nombre a bordar',
  'choice_fields': [
    {
      'label': 'Color del lazo',
      'options': ['Rojo', 'Azul'],
    },
  ],
  'product_variants': [
    {
      'id': 'v1',
      'product_id': 'p1',
      'name': 'Default',
      'options': {},
      'stock': stock,
    },
  ],
  'product_images': [],
});

void main() {
  late List<Map<String, dynamic>> cartBodies;

  Future<void> pumpProduct(
    WidgetTester tester,
    Product product, {
    double width = 1200,
  }) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    cartBodies = [];
    final api = ApiClient(
      baseUrl: 'https://shop.test',
      httpClient: MockClient((request) async {
        if (request.method == 'POST') {
          cartBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(
          jsonEncode({'items': [], 'item_count': 0, 'subtotal_cents': 0}),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productBySlugProvider.overrideWith((ref, slug) async => product),
          currentUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
          cartRepositoryProvider.overrideWithValue(CartRepository(api)),
        ],
        child: const MaterialApp(
          // As in main: Flutter's own texts (the copy menu) in Spanish.
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProductScreen(slug: 'chupetero'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the browser tab shows the product name', (tester) async {
    await pumpProduct(tester, _product());
    expect(
      tester.widget<PageTitle>(find.byType(PageTitle).last).title,
      'Chupetero · Doña Galleta',
    );
  });

  testWidgets('customers don\'t see how many units are left', (tester) async {
    await pumpProduct(tester, _product(stock: 3));
    expect(find.textContaining('Quedan'), findsNothing);
    expect(find.textContaining('3'), findsNothing);
    expect(find.text('Hecho por encargo'), findsNothing);
  });

  testWidgets('stock is ignored: sold out can still be added', (tester) async {
    await pumpProduct(tester, _product(stock: 0, customizable: false));
    expect(find.text('Agotado'), findsNothing);
    expect(find.text('Hecho por encargo'), findsNothing);

    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rojo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();
    expect(cartBodies.single['variant_id'], 'v1');
  });

  testWidgets('a choice must be picked, then it goes to the cart', (
    tester,
  ) async {
    await pumpProduct(tester, _product());
    await tester.enterText(find.byType(TextField).last, 'Lucía');

    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();
    expect(find.text('Elige: Color del lazo'), findsOneWidget);
    expect(cartBodies, isEmpty);

    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Azul').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();

    expect(cartBodies.single, {
      'variant_id': 'v1',
      'quantity': 1,
      'customization': 'Lucía',
      'choices': {'Color del lazo': 'Azul'},
    });
  });

  testWidgets('the text takes many lines: ten names for a pack of ten', (
    tester,
  ) async {
    await pumpProduct(tester, _product());
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.maxLength, 500);
    expect(field.minLines, 3);

    final names = List.generate(10, (i) => 'Nombre número ${i + 1}').join('\n');
    await tester.enterText(find.byType(TextField).last, names);
    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Azul').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();

    expect(cartBodies.single['customization'], names);
  });

  testWidgets('one row per option picks the matching variant', (tester) async {
    Map<String, dynamic> variant(String id, String size, String material) => {
      'id': id,
      'product_id': 'p1',
      'name': '$size · $material',
      'options': {'Tamaño': size, 'Material': material},
      'stock': id == 'v2' ? 0 : 5,
    };
    await pumpProduct(
      tester,
      Product.fromJson({
        'id': 'p1',
        'name': 'Bola',
        'slug': 'bola',
        'base_price_cents': 800,
        'product_variants': [
          variant('v1', '8 cm', 'Cristal'),
          variant('v2', '8 cm', 'Madera'),
          variant('v3', '10 cm', 'Cristal'),
          variant('v4', '10 cm', 'Madera'),
        ],
        'product_images': [],
      }),
    );

    expect(find.text('Tamaño'), findsOneWidget);
    expect(find.text('Material'), findsOneWidget);
    expect(find.textContaining('agotado'), findsNothing);

    await tester.tap(find.text('10 cm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Madera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();

    expect(cartBodies.single['variant_id'], 'v4');
  });

  test('choice lists round-trip through JSON', () {
    final product = _product();
    expect(product.choiceFields.single.options, ['Rojo', 'Azul']);
    expect(product.toJson()['choice_fields'], [
      {
        'label': 'Color del lazo',
        'options': ['Rojo', 'Azul'],
      },
    ]);
  });

  group('copying the text', () {
    /// What the page puts on the clipboard.
    List<String> fakeClipboard(WidgetTester tester) {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return copied;
    }

    Finder selectable(Finder text) =>
        find.ancestor(of: text, matching: find.byType(SelectionArea));

    testWidgets('the name, the price and the description can be selected', (
      tester,
    ) async {
      await pumpProduct(tester, _product(description: 'Hecho **a mano**'));
      expect(selectable(find.text('Chupetero')), findsOneWidget);
      expect(selectable(find.text(formatCents(1200))), findsOneWidget);
      expect(selectable(find.byType(RichDescription)), findsOneWidget);
      // The controls are outside, so their taps aren't taken for selections.
      for (final control in [
        find.byType(FilledButton),
        find.byType(OutlinedButton),
        find.byType(DropdownMenu<String>),
        find.byType(TextField),
      ]) {
        expect(control, findsWidgets);
        expect(selectable(control), findsNothing);
      }
    });

    testWidgets('a long-press on the name copies it', (tester) async {
      final copied = fakeClipboard(tester);
      await pumpProduct(tester, _product(customizable: false), width: 375);

      await tester.longPress(find.text('Chupetero'));
      await tester.pumpAndSettle();
      // The menu is in Spanish, like the rest of the shop.
      expect(find.text('Copy'), findsNothing);
      await tester.tap(find.text('Copiar'));
      await tester.pumpAndSettle();

      expect(copied, ['Chupetero']);
    });

    testWidgets('the description copies as plain text, without its marks', (
      tester,
    ) async {
      final copied = fakeClipboard(tester);
      await pumpProduct(
        tester,
        _product(customizable: false, description: 'Hecho **a mano**'),
        // Wide enough for both buttons in the test font, which is much wider
        // than Raleway (at 375 px «Seleccionar todo» would go to the ⋮ menu).
        width: 600,
      );

      await tester.longPress(find.byType(RichDescription));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seleccionar todo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copiar'));
      await tester.pumpAndSettle();

      expect(copied, ['Hecho a mano']);
    });

    testWidgets('the selectable text is not a stop when tabbing', (
      tester,
    ) async {
      await pumpProduct(tester, _product(description: 'Hecho a mano'));
      final stops = FocusManager.instance.rootScope.traversalDescendants.map(
        (node) => node.debugLabel,
      );
      expect(stops, isNot(contains('Copyable product text')));
    });

    testWidgets('the buttons still work after selecting text', (tester) async {
      await pumpProduct(tester, _product(stock: 5, customizable: false));
      await tester.longPress(find.text('Chupetero'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownMenu<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rojo').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.tap(find.text('Añadir al carrito'));
      await tester.pumpAndSettle();

      expect(cartBodies.single['quantity'], 2);
    });
  });

  group('sharing', () {
    /// Records what the share button opens: wa.me on the web, the share
    /// sheet's text in the app.
    ({List<(Uri, LaunchMode)> opened, List<String> shared}) fakeSharing({
      required bool web,
    }) {
      final opened = <(Uri, LaunchMode)>[];
      final shared = <String>[];
      final savedOpener = urlOpener;
      final savedSharer = textSharer;

      urlOpener =
          (url, {webOnlyWindowName, mode = LaunchMode.platformDefault}) async {
            opened.add((url, mode));
            return true;
          };
      textSharer = (text) async => shared.add(text);
      debugShareThroughWhatsApp = web;
      addTearDown(() {
        urlOpener = savedOpener;
        textSharer = savedSharer;
        debugShareThroughWhatsApp = null;
      });
      return (opened: opened, shared: shared);
    }

    testWidgets('on the web it opens WhatsApp with the name and the link', (
      tester,
    ) async {
      final sharing = fakeSharing(web: true);
      await pumpProduct(tester, _product());

      final button = find.widgetWithText(
        OutlinedButton,
        'Compartir por WhatsApp',
      );
      expect(button, findsOneWidget);
      // Right below «Añadir al carrito», never above it.
      expect(
        tester.getTopLeft(button).dy,
        greaterThan(tester.getBottomLeft(find.text('Añadir al carrito')).dy),
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      // Screen readers hear where it leads, and can still activate it.
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(button),
        matchesSemantics(
          label: 'Compartir por WhatsApp',
          hint: 'Se abre WhatsApp, en una pestaña nueva o en su app',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantics.dispose();

      await tester.tap(button);
      await tester.pump();

      expect(sharing.shared, isEmpty);
      expect(sharing.opened, hasLength(1));
      final (url, mode) = sharing.opened.single;
      expect(mode, LaunchMode.externalApplication);
      expect(url.host, 'wa.me');
      final text = url.queryParameters['text']!;
      expect(
        text,
        startsWith('Mira lo que he visto en Doña Galleta: Chupetero\n'),
      );
      expect(text, endsWith('/product/chupetero'));
      expect(url.toString(), contains('Do%C3%B1a%20Galleta'));
    });

    testWidgets('on a phone it spans the width, like «Añadir al carrito»', (
      tester,
    ) async {
      fakeSharing(web: true);
      await pumpProduct(tester, _product(), width: 375);
      expect(tester.takeException(), isNull);

      final share = find.widgetWithText(
        OutlinedButton,
        'Compartir por WhatsApp',
      );
      final add = find.widgetWithText(FilledButton, 'Añadir al carrito');
      expect(
        tester.getTopLeft(share).dy,
        greaterThan(tester.getBottomLeft(add).dy),
      );
      expect(tester.getTopRight(share).dx, tester.getTopRight(add).dx);
    });

    testWidgets('in the app it opens the share sheet with the same text', (
      tester,
    ) async {
      final sharing = fakeSharing(web: false);
      await pumpProduct(tester, _product());

      expect(find.text('Compartir por WhatsApp'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Compartir'));
      await tester.pump();

      expect(sharing.opened, isEmpty);
      expect(sharing.shared, [
        productShareMessage(name: 'Chupetero', slug: 'chupetero'),
      ]);
    });
  });
}
