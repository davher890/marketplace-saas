import 'package:dona_galleta/features/catalog/category_screen.dart';
import 'package:dona_galleta/models/category.dart';
import 'package:dona_galleta/models/product.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  late List<({String slug, ProductSort sort})> loaded;

  Future<GoRouter> pumpCategory(
    WidgetTester tester,
    String location, {
    Category category = const Category(
      id: 'c1',
      name: 'Navidad',
      slug: 'navidad',
    ),
  }) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    loaded = [];
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/c/:slug',
          builder: (_, state) => Scaffold(
            body: SingleChildScrollView(
              child: CategoryScreen(
                slug: state.pathParameters['slug']!,
                sort: ProductSort.fromUrl(state.uri.queryParameters['orden']),
              ),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesProvider.overrideWith(
            (ref) async => [category],
          ),
          categoryProductsProvider.overrideWith((ref, key) async {
            loaded.add(key);
            return <Product>[];
          }),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('lists the cheapest first by default', (tester) async {
    await pumpCategory(tester, '/c/navidad');
    expect(loaded.last, (slug: 'navidad', sort: ProductSort.price));
    expect(find.text('Precio: de menor a mayor'), findsWidgets);
  });

  testWidgets(
    'choosing "Nombre" reloads in that order and keeps it in the URL',
    (tester) async {
      final router = await pumpCategory(tester, '/c/navidad');
      await tester.tap(find.byType(DropdownMenu<ProductSort>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre (A–Z)').last);
      await tester.pumpAndSettle();

      expect(router.state.uri.toString(), '/c/navidad?orden=nombre');
      expect(loaded.last, (slug: 'navidad', sort: ProductSort.name));
    },
  );

  testWidgets('the order in the URL is kept when opening the page', (
    tester,
  ) async {
    await pumpCategory(tester, '/c/navidad?orden=precio-desc');
    expect(loaded.last, (slug: 'navidad', sort: ProductSort.priceDesc));
    expect(find.text('Precio: de mayor a menor'), findsWidgets);
  });

  testWidgets(
    'the first paragraph of the description goes above the products and the rest below',
    (tester) async {
      await pumpCategory(
        tester,
        '/c/navidad',
        category: const Category(
          id: 'c1',
          name: 'Navidad',
          slug: 'navidad',
          description: 'Adornos **a mano**.\n\nSegundo párrafo.\n\nTercero.',
        ),
      );
      final intro = find.text('Adornos a mano.', findRichText: true);
      final more = find.text(
        'Segundo párrafo.\n\nTercero.',
        findRichText: true,
      );
      expect(intro, findsOneWidget);
      expect(more, findsOneWidget);
      final sort = tester.getTopLeft(find.byType(DropdownMenu<ProductSort>));
      expect(tester.getTopLeft(intro).dy, lessThan(sort.dy));
      expect(tester.getTopLeft(more).dy, greaterThan(sort.dy));
      // The marks are formatting, not text.
      expect(find.textContaining('**', findRichText: true), findsNothing);
    },
  );

  group('splitDescription', () {
    test('empty or missing: nothing', () {
      expect(splitDescription(null), (null, null));
      expect(splitDescription('  \n '), (null, null));
    });
    test('one paragraph: all of it above', () {
      expect(splitDescription(' Hola\nmundo '), ('Hola\nmundo', null));
    });
    test('several paragraphs: the first above, the rest below', () {
      expect(splitDescription('Uno\n \nDos\n\nTres'), ('Uno', 'Dos\n\nTres'));
    });
  });
}
