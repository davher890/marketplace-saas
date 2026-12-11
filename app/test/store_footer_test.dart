import 'package:dona_galleta/core/analytics/cookie_consent.dart';
import 'package:dona_galleta/core/site_links.g.dart';
import 'package:dona_galleta/core/site_pages.dart';
import 'package:dona_galleta/features/shell/store_shell.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/widgets/social_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  Future<void> pumpFooter(
    WidgetTester tester, {
    required double width,
    TargetPlatform platform = TargetPlatform.android,
    bool analytics = false,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsConsentStoreProvider.overrideWithValue(
            _FakeConsentStore(available: analytics),
          ),
          shopSettingsProvider.overrideWith(
            (ref) async => const ShopSettings(
              shippingFlatCents: 600,
              contactEmail: 'hola@example.es',
              contactPhone: '600 000 000',
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(platform: platform),
          home: const Scaffold(
            body: Stack(
              children: [
                StorePage(child: SizedBox(height: 100)),
                CookieBanner(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [375.0, 1280.0]) {
    testWidgets('the footer links the shared social profiles (${width}px)', (
      tester,
    ) async {
      await pumpFooter(tester, width: width);
      expect(tester.takeException(), isNull);

      // Column order: wordmark, Contacto, Información, Síguenos.
      final headings = ['Contacto', 'Información', 'Síguenos'];
      for (final heading in headings) {
        expect(find.text(heading), findsOneWidget);
      }
      final ys = [
        for (final heading in headings) tester.getTopLeft(find.text(heading)),
      ];
      // Side by side when wide, stacked on phones: either way, in reading order.
      for (var i = 1; i < ys.length; i++) {
        expect(
          ys[i].dy > ys[i - 1].dy ||
              (ys[i].dy == ys[i - 1].dy && ys[i].dx > ys[i - 1].dx),
          isTrue,
        );
      }

      for (final link in siteSocialLinks) {
        expect(find.text(link.name), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is SocialIcon && w.network == SocialNetwork.named(link.name),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            '${link.name} de Doña Galleta (se abre en una pestaña nueva)',
          ),
          findsOneWidget,
        );
      }
    });
  }

  // Footer links: 44 px tap targets on touch screens (Android/iOS, or under
  // 600 px wide), 24 px with a mouse.
  Future<void> expectLinkHeights(WidgetTester tester, double height) async {
    for (final label in [
      'Sobre nosotras',
      'Preguntas frecuentes',
      'Política de privacidad',
      'hola@example.es',
      '600 000 000',
      ...siteSocialLinks.map((l) => l.name),
    ]) {
      final link = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(link).height, height, reason: label);
    }
    // Back to back: the next link starts where the previous one ends.
    expect(
      tester.getTopLeft(find.text('Preguntas frecuentes')).dy -
          tester.getTopLeft(find.text('Sobre nosotras')).dy,
      height,
    );
  }

  testWidgets('footer links are 44 px tall on touch platforms', (tester) async {
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.iOS);
    await expectLinkHeights(tester, 44);
  });

  testWidgets('footer links are 44 px tall on narrow windows', (tester) async {
    await pumpFooter(tester, width: 375, platform: TargetPlatform.macOS);
    await expectLinkHeights(tester, 44);
  });

  testWidgets('footer links keep the 24 px rhythm on desktop', (tester) async {
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.macOS);
    await expectLinkHeights(tester, 24);
  });

  // Layout as the standalone pages' footer: one row from 960 px, centred on
  // tablets, from the left on phones.
  Rect tagline(WidgetTester tester) =>
      tester.getRect(find.text('Diseñado y hecho a mano en España.'));
  // The inner Wrap of the three link columns: the narrower of the two
  // Wraps around "Contacto".
  Rect linkGroup(WidgetTester tester) {
    final wraps = find.ancestor(
      of: find.text('Contacto'),
      matching: find.byType(Wrap),
    );
    final rects = [
      for (final e in wraps.evaluate()) tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.width.compareTo(b.width));
    return rects.first;
  }

  testWidgets('footer: wordmark centred above the centred links at 768 px', (
    tester,
  ) async {
    await pumpFooter(tester, width: 768);
    final brand = tagline(tester), group = linkGroup(tester);
    expect(brand.bottom, lessThan(group.top));
    expect(brand.center.dx, closeTo(384, 1));
    expect(group.center.dx, closeTo(384, 1));
  });

  // Below 960 px the wordmark goes on top even when the row would fit (as
  // the pages' `flex-direction: column`): the test font is scaled down so
  // that it would.
  testWidgets('footer: wordmark on top up to 959 px, even with room', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpFooter(tester, width: 950);
    final brand = tagline(tester), group = linkGroup(tester);
    expect(brand.bottom, lessThan(group.top));
    expect(brand.center.dx, closeTo(475, 1));
    expect(group.center.dx, closeTo(475, 1));
  });

  testWidgets('footer: from the left on phones (375 px)', (tester) async {
    await pumpFooter(tester, width: 375);
    final brand = tagline(tester), group = linkGroup(tester);
    expect(brand.bottom, lessThan(group.top));
    expect(brand.left, 24);
    expect(group.left, 24);
  });

  testWidgets('footer: one row at 1280 px, wordmark left, links right', (
    tester,
  ) async {
    // The test font draws every glyph as a full square, far wider than
    // Raleway: scale the text down to about the real fonts' widths.
    tester.platformDispatcher.textScaleFactorTestValue = 0.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpFooter(tester, width: 1280);
    final brand = tagline(tester), group = linkGroup(tester);
    expect(group.left, greaterThan(brand.right));
    expect(group.top, lessThan(brand.bottom));
    // Spread across the 1100 px row, centred in the window.
    expect(brand.left, closeTo((1280 - 1100) / 2, 1));
    expect(group.right, closeTo(1280 - (1280 - 1100) / 2, 1));
  });

  /// Records what the footer opens instead of opening it.
  List<(String, String?, LaunchMode)> recordOpened() {
    final opened = <(String, String?, LaunchMode)>[];
    final saved = urlOpener;
    urlOpener =
        (url, {webOnlyWindowName, mode = LaunchMode.platformDefault}) async {
          opened.add((url.toString(), webOnlyWindowName, mode));
          return true;
        };
    addTearDown(() => urlOpener = saved);
    return opened;
  }

  testWidgets('Información lists the shared links, in order', (tester) async {
    await pumpFooter(tester, width: 1280, analytics: true);
    expect(siteInfoLinks.map((l) => l.label), [
      'Sobre nosotras',
      'Preguntas frecuentes',
      'Política de privacidad',
      'Cookies',
    ]);
    final ys = [
      for (final link in siteInfoLinks)
        tester.getTopLeft(find.text(link.label)).dy,
    ];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: siteInfoLinks[i].label);
    }
  });

  testWidgets('no Cookies link without analytics', (tester) async {
    await pumpFooter(tester, width: 1280);
    expect(find.text('Política de privacidad'), findsOneWidget);
    expect(find.text('Cookies'), findsNothing);
  });

  testWidgets('the Cookies link reopens the banner', (tester) async {
    final opened = recordOpened();
    await pumpFooter(tester, width: 1280, analytics: true);
    expect(find.text('Aceptar'), findsNothing);
    await tester.ensureVisible(find.text('Cookies'));
    await tester.tap(find.text('Cookies'));
    await tester.pumpAndSettle();
    expect(find.text('Aceptar'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('the shop\'s own pages open in the same tab', (tester) async {
    final opened = recordOpened();
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.macOS);
    for (final label in [
      'Sobre nosotras',
      'Preguntas frecuentes',
      'Política de privacidad',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(
      [for (final (url, window, _) in opened) (Uri.parse(url).path, window)],
      [
        ('/nosotros', '_self'),
        ('/preguntas-frecuentes', '_self'),
        ('/privacidad', '_self'),
      ],
    );
  });

  testWidgets('email and phone open the mail app and the phone', (
    tester,
  ) async {
    final opened = recordOpened();
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.macOS);
    for (final label in ['hola@example.es', '600 000 000']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(
      [for (final (url, _, _) in opened) url],
      ['mailto:hola@example.es', 'tel:600000000'],
    );
  });

  testWidgets('social links open the shared URLs in a new tab', (tester) async {
    final opened = recordOpened();
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.macOS);
    for (final link in siteSocialLinks) {
      await tester.ensureVisible(find.text(link.name));
      await tester.tap(find.text(link.name));
    }
    expect(opened, [
      for (final link in siteSocialLinks)
        (link.url, null, LaunchMode.externalApplication),
    ]);
    expect(siteSocialLinks.map((l) => l.url), [
      'https://www.instagram.com/dona_galleta/',
      'https://www.facebook.com/donagalletashop/',
    ]);
  });
}

/// Stands in for the page's Tag Manager loader; the visitor chose already.
class _FakeConsentStore implements AnalyticsConsentStore {
  _FakeConsentStore({required this.available});

  @override
  final bool available;

  @override
  String? get stored => 'denied';

  @override
  void save({required bool granted}) {}
}
