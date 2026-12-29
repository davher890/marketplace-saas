import 'dart:convert';

import 'package:dona_galleta/features/admin/admin_settings_screen.dart';
import 'package:dona_galleta/features/admin/product_form_screen.dart';
import 'package:dona_galleta/models/costs.dart';
import 'package:dona_galleta/models/product.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/admin_repository.dart';
import 'package:dona_galleta/repositories/api_client.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Long enough for its first and last fields to be screens apart.
final _product = {
  'id': 'p1',
  'name': 'Bola',
  'slug': 'bola',
  'base_price_cents': 800,
  'is_active': true,
  'category_ids': <String>[],
  'cost_cents': 300,
  'choice_fields': [
    for (final label in ['Lazo', 'Hilo', 'Caja', 'Tarjeta'])
      {
        'label': label,
        'options': ['Rojo', 'Azul'],
      },
  ],
  'product_variants': [
    for (var i = 0; i < 12; i++)
      {
        'id': 'v$i',
        'product_id': 'p1',
        'name': '$i cm',
        'options': {'Tamaño': '$i cm'},
        'price_cents': 1000 + i,
        'cost_cents': 400 + i,
        'position': i,
      },
  ],
  'product_images': <Map<String, dynamic>>[],
};

const _settings = ShopSettings(
  shippingFlatCents: 495,
  shippingMadridCents: 300,
  freeShippingThresholdCents: 5000,
  contactEmail: 'hola@example.com',
);

const _boxes = CostSettings(boxSCents: 25, boxMCents: 50, boxLCents: 100);

void main() {
  /// Bodies of the requests that save something.
  late List<Map<String, dynamic>> saved;

  Future<void> pump(WidgetTester tester, Widget screen, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    saved = [];
    final api = ApiClient(
      baseUrl: 'https://shop.test',
      httpClient: MockClient((request) async {
        if (request.method != 'GET') {
          saved.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(
          jsonEncode(_product),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(body: screen),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(AdminRepository(api)),
          adminCategoriesProvider.overrideWith((ref) async => []),
          suppliersProvider.overrideWith((ref) async => []),
          costSettingsProvider.overrideWith((ref) async => _boxes),
          shopSettingsProvider.overrideWith((ref) async => _settings),
          adminProductProvider.overrideWith(
            (ref, id) async => Product.fromJson(_product),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  ScrollPosition scroll(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  Future<void> scrollToEnd(WidgetTester tester) async {
    // A lazy list only estimates where it ends.
    for (var i = 0; i < 20; i++) {
      scroll(tester).jumpTo(scroll(tester).maxScrollExtent);
      await tester.pumpAndSettle();
    }
  }

  /// Types [text] in [target] and leaves the field: while it has the focus, no
  /// list disposes it.
  Future<void> type(WidgetTester tester, Finder target, String text) async {
    await tester.enterText(target, text);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FilledButton, label));
    await tester.pumpAndSettle();
  }

  /// Nothing was sent, and the cursor is in [target], in view with its [error].
  void expectStoppedAt(WidgetTester tester, Finder target, String error) {
    expect(tester.takeException(), isNull);
    expect(saved, isEmpty);
    final message = find.descendant(of: target, matching: find.text(error));
    expect(message.hitTestable(), findsOneWidget);
    final editable = tester.widget<EditableText>(
      find.descendant(of: target, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasPrimaryFocus, isTrue);
  }

  for (final (device, size) in [
    ('on a phone', const Size(390, 844)),
    ('at 1280x900', const Size(1280, 900)),
  ]) {
    group('product form $device: saving from the end stops at', () {
      for (final (name, label, text, error) in [
        ('an empty name', 'Nombre *', '', 'Obligatorio'),
        ('an empty price', 'Precio (€) *', '', 'Importe no válido'),
        ('an invalid cost', 'Coste (€)', '3,x', 'Importe no válido'),
      ]) {
        testWidgets(name, (tester) async {
          await pump(tester, const ProductFormScreen(productId: 'p1'), size);
          await type(tester, field(label).first, text);
          await scrollToEnd(tester);
          expect(field(label).first.hitTestable(), findsNothing);

          await tap(tester, 'Guardar cambios');
          expectStoppedAt(tester, field(label).first, error);
        });
      }
    });

    group('product form $device: saving from the top stops at', () {
      for (final label in ['Precio (€)', 'Coste (€)']) {
        testWidgets('an invalid variant $label', (tester) async {
          await pump(tester, const ProductFormScreen(productId: 'p1'), size);
          await scrollToEnd(tester);
          await type(tester, field(label).last, '10,x');
          scroll(tester).jumpTo(0);
          await tester.pumpAndSettle();
          expect(field('Nombre *').hitTestable(), findsOneWidget);

          await tap(tester, 'Guardar cambios');
          expectStoppedAt(tester, field(label).last, 'No válido');
        });
      }
    });

    testWidgets('product form $device: edits at both ends are sent once', (
      tester,
    ) async {
      await pump(tester, const ProductFormScreen(productId: 'p1'), size);
      await type(tester, field('Precio (€) *'), '9,50');
      await type(tester, field('Coste (€)').first, '');
      await scrollToEnd(tester);
      await type(tester, field('Precio (€)').last, '12');
      await tap(tester, 'Guardar cambios');

      final body = saved.single;
      expect(body['name'], 'Bola');
      expect(body['base_price_cents'], 950);
      expect(body['cost_cents'], isNull);
      final variants = (body['variants'] as List).cast<Map<String, dynamic>>();
      expect(variants.map((v) => v['id']), [
        for (var i = 0; i < 12; i++) 'v$i',
      ]);
      expect(variants.map((v) => v['price_cents']), [
        for (var i = 0; i < 11; i++) 1000 + i,
        1200,
      ]);
      expect(variants.map((v) => v['cost_cents']), [
        for (var i = 0; i < 12; i++) 400 + i,
      ]);
    });
  }

  group('shop settings on a small screen', () {
    // A phone on its side: the shipping prices are far from the button.
    const size = Size(640, 200);

    Future<void> showSave(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Guardar'),
        80,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    for (final (label, text) in [
      ('Envío (€)', ''),
      ('Envío en Madrid (€)', '3,x'),
    ]) {
      testWidgets('saving stops at an invalid $label', (tester) async {
        await pump(tester, const AdminSettingsScreen(), size);
        await type(tester, field(label), text);
        await showSave(tester);
        expect(field(label).hitTestable(), findsNothing);

        await tap(tester, 'Guardar');
        expectStoppedAt(tester, field(label), 'Importe no válido');
      });
    }

    testWidgets('a valid edit is sent once', (tester) async {
      await pump(tester, const AdminSettingsScreen(), size);
      await type(tester, field('Envío (€)'), '5,50');
      await showSave(tester);
      await tap(tester, 'Guardar');
      expect(saved.single, {..._settings.toJson(), 'shipping_flat_cents': 550});
    });

    testWidgets('a box price typed and scrolled away is kept', (tester) async {
      await pump(tester, const AdminSettingsScreen(), size);
      await scrollToEnd(tester);
      await tester.ensureVisible(field('Caja M (€)'));
      await type(tester, field('Caja M (€)'), '0,60');
      scroll(tester).jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Guardar precios'),
        80,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('0,60'), findsOneWidget);
    });
  });
}
