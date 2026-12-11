import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/cookie_consent.dart';
import '../core/site_links.g.dart';
import '../core/site_pages.dart';
import '../core/theme.dart';
import '../repositories/catalog_repository.dart';
import 'common.dart';
import 'decor.dart';
import 'social_icons.dart';

/// The site's footer, at the bottom of every storefront page.
///
/// The standalone pages (`/nosotros`, `/preguntas-frecuentes`, `/privacidad`)
/// render the same footer in HTML (`siteFooterHtml` in
/// server/services/seo.ts). Both take their Información and Síguenos links
/// from shared/site_links.json (here through core/site_links.g.dart), so they
/// can't drift apart: change the links there, not here.
class SiteFooter extends ConsumerWidget {
  const SiteFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(shopSettingsProvider).value;
    final email = settings?.contactEmail;
    final phone = settings?.contactPhone;
    final consent = ref.read(cookieConsentProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final heading = textTheme.headlineMedium?.copyWith(color: AppColors.cream);
    final body = textTheme.bodyMedium?.copyWith(color: AppColors.cream);

    // As the standalone pages' footer (SITE_CSS in server/services/seo.ts):
    // one row from 960 px; below that the wordmark always on top (centred on
    // tablets, from the left on phones) and the link columns below it.
    final width = MediaQuery.sizeOf(context).width;
    final oneRow = width >= 960;
    final centred = width >= 600 && !oneRow;
    final wordmark = Column(
      crossAxisAlignment: centred
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          shopName,
          style: AppTheme.wordmark(size: 40, color: AppColors.cream),
        ),
        const SizedBox(height: 4),
        Text(
          'Diseñado y hecho a mano en España.',
          style: body,
          textAlign: centred ? TextAlign.center : TextAlign.start,
        ),
      ],
    );
    // Links back to back in every column: each one is a full tap target
    // (_footerLinkHeight), which keeps the lines' rhythm.
    final columns = [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Contacto', style: heading),
          const SizedBox(height: 8),
          if (email != null) _FooterLink(email, onTap: () => openEmail(email)),
          if (phone != null) _FooterLink(phone, onTap: () => openPhone(phone)),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Información', style: heading),
          const SizedBox(height: 8),
          for (final link in siteInfoLinks)
            if (!link.isCookies)
              _FooterLink(link.label, onTap: () => openSitePage(link.path))
            // Lets visitors change their analytics cookies choice at any
            // time; only where there is analytics to choose about.
            else if (consent.available)
              _FooterLink(link.label, onTap: consent.reopen),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Síguenos', style: heading),
          const SizedBox(height: 8),
          for (final link in siteSocialLinks) _SocialLink(link),
        ],
      ),
    ];
    // The three link columns wrap as a group: no column left alone next to
    // the wordmark. Top-aligned, so the column headings share a line.
    final links = Wrap(
      spacing: 64,
      runSpacing: 24,
      alignment: centred ? WrapAlignment.center : WrapAlignment.start,
      children: columns,
    );

    return Container(
      margin: const EdgeInsets.only(top: 64),
      color: AppColors.cocoa,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        children: [
          // A running stitch along the top edge, like a hem.
          const StitchDivider(width: 240, color: AppColors.cream),
          const SizedBox(height: 20),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              // Full width, so the alignments place the runs within it.
              child: SizedBox(
                width: double.infinity,
                child: oneRow
                    ? Wrap(
                        spacing: 64,
                        runSpacing: 24,
                        alignment: WrapAlignment.spaceBetween,
                        children: [wordmark, links],
                      )
                    // Stacked, as the pages' `flex-direction: column` under
                    // 960 px: never side by side, even when they would fit.
                    : Column(
                        crossAxisAlignment: centred
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [wordmark, const SizedBox(height: 24), links],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How tall a footer link is: 44 px on touch screens (Android/iOS, including
/// mobile browsers, or any window narrower than 600 px), as Apple's and
/// WCAG 2.5.5's tap target; 24 px with a mouse, the 20 px lines 4 px apart.
double _footerLinkHeight(BuildContext context) {
  final platform = Theme.of(context).platform;
  final touch =
      platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS ||
      MediaQuery.sizeOf(context).width < 600;
  return touch ? 44 : 24;
}

/// Footer links: cream, underlined, in the body text (bodyMedium, 14/20),
/// as `.site-footer a` on the standalone pages.
TextStyle? _linkStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.cream,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.cream,
    );

/// A footer link's tap target, as `.site-footer a` on the standalone pages:
/// no Material ink on hover or tap, and a 3 px cream ring 3 px around it,
/// rounded 6 px, when it has the keyboard focus (`a:focus-visible`).
/// [builder] gets whether the link is hovered or focused, for the social
/// icons' wiggle.
class _FooterAnchor extends StatefulWidget {
  const _FooterAnchor({required this.onTap, required this.builder});

  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool active) builder;

  @override
  State<_FooterAnchor> createState() => _FooterAnchorState();
}

class _FooterAnchorState extends State<_FooterAnchor> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // Only keyboard focus shows the ring, as :focus-visible.
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return InkWell(
      onTap: widget.onTap,
      onHover: (value) => setState(() => _hovered = value),
      onFocusChange: (value) => setState(() => _focused = value),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _footerLinkHeight(context)),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            widget.builder(context, _hovered || _focused),
            if (ring)
              Positioned.fill(
                left: -6,
                top: -6,
                right: -6,
                bottom: -6,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.cream, width: 3),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FooterLink extends StatelessWidget {
  const _FooterLink(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      child: _FooterAnchor(
        onTap: onTap,
        builder: (context, _) => Text(label, style: _linkStyle(context)),
      ),
    );
  }
}

/// A profile of the shop: its icon and name, opening in a new tab / the
/// network's app. On hover or focus the icon tilts and grows a little
/// (200 ms), as on the standalone pages; still with reduced motion.
class _SocialLink extends StatelessWidget {
  const _SocialLink(this.link);

  final SiteSocialLink link;

  @override
  Widget build(BuildContext context) {
    final network = SocialNetwork.named(link.name);
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      link: true,
      // It leaves the shop (a new tab / the network's app): say so.
      label: '${link.name} de $shopName (se abre en una pestaña nueva)',
      excludeSemantics: true,
      child: _FooterAnchor(
        onTap: () => openExternalPage(link.url),
        builder: (context, active) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (network != null) ...[
              AnimatedRotation(
                turns: active && !still ? -8 / 360 : 0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.ease,
                child: AnimatedScale(
                  scale: active && !still ? 1.1 : 1,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.ease,
                  child: SocialIcon(network),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(link.name, style: _linkStyle(context)),
          ],
        ),
      ),
    );
  }
}
