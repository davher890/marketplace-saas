import 'dart:async';

import 'package:dona_galleta/core/auth.dart';
import 'package:dona_galleta/core/locale.dart';
import 'package:dona_galleta/core/router.dart';
import 'package:dona_galleta/core/theme.dart';
import 'package:dona_galleta/features/catalog/product_card.dart';
import 'package:dona_galleta/models/category.dart';
import 'package:dona_galleta/models/product.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/repositories/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final _bolso = _bolsoWith();

Product _bolsoWith({String? seoTitle}) => Product.fromJson({
  'id': 'p1',
  'name': 'Bolso de rafia',
  'slug': 'bolso-de-rafia',
  'seo_title': seoTitle,
  'base_price_cents': 2500,
  'product_variants': [
    {
      'id': 'v1',
      'product_id': 'p1',
      'name': 'Default',
      'options': {},
      'stock': null,
    },
  ],
  'product_images': [],
});

void main() {
  /// The addresses the app hands to the browser (on the web, each one
  /// becomes a pushState / replaceState of the address bar).
  late List<String> addresses;

  /// The address and tab title changes, in the order the browser gets them:
  /// analytics records a page view when the address changes, with the tab
  /// title the page has at that moment.
  late List<String> browser;

  /// The tab title when the browser's address changed to [address] (what a
  /// page view recorded at that moment would carry).
  String? titleAt(String address) {
    final at = browser.lastIndexOf('address: $address');
    expect(at, isNot(-1), reason: '$address was never shown');
    final title = browser
        .take(at)
        .lastWhere((e) => e.startsWith('title: '), orElse: () => '');
    return title.isEmpty ? null : title.substring('title: '.length);
  }

  /// When set, the product page waits for it, like a slow connection.
  Completer<Product?>? loading;

  Future<GoRouter> pumpShop(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    addresses = [];
    browser = [];
    loading = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setApplicationSwitcherDescription') {
          browser.add('title: ${(call.arguments as Map)['label']}');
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
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        if (call.method == 'routeInformationUpdated') {
          final uri = (call.arguments as Map)['uri'] as String;
          addresses.add(uri);
          browser.add('address: $uri');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        null,
      ),
    );

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        isAdminProvider.overrideWith((ref) async => false),
        categoriesProvider.overrideWith(
          (ref) async => const [
            Category(id: 'c1', name: 'Bolsos', slug: 'bolsos'),
          ],
        ),
        featuredProductsProvider.overrideWith((ref) async => []),
        categoryProductsProvider.overrideWith((ref, key) async => [_bolso]),
        productBySlugProvider.overrideWith(
          (ref, slug) => loading?.future ?? Future.value(_bolso),
        ),
        shopSettingsProvider.overrideWith(
          (ref) async => const ShopSettings(shippingFlatCents: 500),
        ),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go('/c/bolsos');
    await tester.pumpAndSettle();
    return router;
  }

  /// What the browser sends on Back, Forward or a typed address.
  Future<void> browserOpens(
    WidgetTester tester,
    String location, {
    bool settle = true,
  }) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': location}),
      ),
      (_) {},
    );
    // Without settling, the product (still loading) is only given time to
    // open: the redirect check and the page transition.
    settle
        ? await tester.pumpAndSettle()
        : await tester.pump(const Duration(milliseconds: 300));
  }

  setUp(() => GoRouter.optionURLReflectsImperativeAPIs = true); // As in main.
  tearDown(() => GoRouter.optionURLReflectsImperativeAPIs = false);

  testWidgets('a product opened from a category shows its own address', (
    tester,
  ) async {
    final router = await pumpShop(tester);
    expect(addresses.last, '/c/bolsos');

    await tester.tap(find.byType(ProductCard));
    await tester.pumpAndSettle();

    expect(find.text('Añadir al carrito'), findsOneWidget);
    expect(addresses.last, '/product/bolso-de-rafia');

    // Back (the page's arrow or the browser's) returns to the category.
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pumpAndSettle();
    expect(addresses.last, '/c/bolsos');
    expect(find.byType(ProductCard), findsOneWidget);
  });

  testWidgets('the tab never shows the page before at the new address', (
    tester,
  ) async {
    await pumpShop(tester);
    loading = Completer();
    browser.clear();

    await tester.tap(find.byType(ProductCard));
    await tester.pump();
    // Not "Bolsos": the card passed the product's name, shown while it loads.
    expect(titleAt('/product/bolso-de-rafia'), 'Bolso de rafia · Doña Galleta');

    loading!.complete(_bolsoWith(seoTitle: 'Bolso de rafia natural'));
    await tester.pumpAndSettle();
    // Once loaded, the product's own title for search engines, if it has one.
    expect(browser.last, 'title: Bolso de rafia natural · Doña Galleta');
  });

  testWidgets('without a name to go on, the tab shows the shop meanwhile', (
    tester,
  ) async {
    await pumpShop(tester);
    loading = Completer();
    browser.clear();

    // A typed address, a reload or a link from outside: no name passed.
    await browserOpens(tester, '/product/bolso-de-rafia', settle: false);
    expect(find.text('Añadir al carrito'), findsNothing); // Still loading.
    expect(titleAt('/product/bolso-de-rafia'), 'Doña Galleta');

    loading!.complete(_bolso);
    await tester.pumpAndSettle();
    expect(browser.last, 'title: Bolso de rafia · Doña Galleta');
  });

  testWidgets('back from a product gives the tab the category title again', (
    tester,
  ) async {
    final router = await pumpShop(tester);
    await tester.tap(find.byType(ProductCard));
    await tester.pumpAndSettle();
    browser.clear();

    router.pop();
    await tester.pumpAndSettle();

    expect(titleAt('/c/bolsos'), 'Bolsos · Doña Galleta');
  });

  testWidgets('the browser\'s Back and Forward move between the pages', (
    tester,
  ) async {
    await pumpShop(tester);
    await tester.tap(find.byType(ProductCard));
    await tester.pumpAndSettle();

    await browserOpens(tester, '/c/bolsos'); // Back.
    expect(find.byType(ProductCard), findsOneWidget);
    expect(find.text('Añadir al carrito'), findsNothing);
    expect(titleAt('/c/bolsos'), 'Bolsos · Doña Galleta');

    await browserOpens(tester, '/product/bolso-de-rafia'); // Forward.
    expect(find.text('Añadir al carrito'), findsOneWidget);
    expect(titleAt('/product/bolso-de-rafia'), 'Bolso de rafia · Doña Galleta');
  });

  testWidgets('an order\'s address asks to sign in first and comes back', (
    tester,
  ) async {
    await pumpShop(tester);
    await browserOpens(tester, '/orders/o1');
    expect(addresses.last, '/login?from=%2Forders%2Fo1');
  });
}
