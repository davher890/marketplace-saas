import 'package:dona_galleta/core/site_pages.dart';
import 'package:dona_galleta/features/shell/store_shell.dart';
import 'package:dona_galleta/models/shop_settings.dart';
import 'package:dona_galleta/repositories/catalog_repository.dart';
import 'package:dona_galleta/widgets/social_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpFooter(
    WidgetTester tester, {
    required double width,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
          home: const Scaffold(body: StorePage(child: SizedBox(height: 100))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [375.0, 1280.0]) {
    testWidgets('the footer links Instagram and Facebook (${width}px)', (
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

      for (final network in SocialNetwork.values) {
        expect(find.text(network.label), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is SocialIcon && w.network == network,
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            '${network.label} de Doña Galleta (se abre en una pestaña nueva)',
          ),
          findsOneWidget,
        );
      }
      expect(
        SocialNetwork.instagram.url,
        'https://www.instagram.com/dona_galleta/',
      );
      expect(
        SocialNetwork.facebook.url,
        'https://www.facebook.com/donagalletashop/',
      );
    });
  }

  // Footer links: 44 px tap targets on touch screens (Android/iOS, or under
  // 600 px wide), 24 px with a mouse.
  Future<void> expectLinkHeights(WidgetTester tester, double height) async {
    for (final label in [
      'Sobre nosotras',
      'Preguntas frecuentes',
      'Política de privacidad',
      ...SocialNetwork.values.map((n) => n.label),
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

  testWidgets('the shop\'s own pages open in the same tab', (tester) async {
    final opened = <(String, String?)>[];
    final saved = urlOpener;
    urlOpener = (url, {webOnlyWindowName}) async {
      opened.add((url.path, webOnlyWindowName));
      return true;
    };
    addTearDown(() => urlOpener = saved);
    await pumpFooter(tester, width: 1280, platform: TargetPlatform.macOS);
    for (final label in [
      'Sobre nosotras',
      'Preguntas frecuentes',
      'Política de privacidad',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(opened, [
      ('/nosotros', '_self'),
      ('/preguntas-frecuentes', '_self'),
      ('/privacidad.html', '_self'),
    ]);
  });
}
