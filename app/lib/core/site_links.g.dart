// GENERATED from shared/site_links.json — run npm run gen:site-links
// (scripts/gen-site-links.ts). Do not edit by hand.

/// A link in the footer's Información column.
class SiteLink {
  const SiteLink(this.label, this.path, {this.isCookies = false});

  final String label;

  /// Path on this site, e.g. `/nosotros` (`/?cookies` for the cookies link).
  final String path;

  /// Reopens the analytics cookie banner instead of opening a page.
  final bool isCookies;
}

/// One of the shop's profiles elsewhere, with the name shown in links.
class SiteSocialLink {
  const SiteSocialLink(this.name, this.url);

  final String name;
  final String url;
}

/// The footer's Información column, in order.
const siteInfoLinks = <SiteLink>[
  SiteLink('Sobre nosotras', '/nosotros'),
  SiteLink('Preguntas frecuentes', '/preguntas-frecuentes'),
  SiteLink('Política de privacidad', '/privacidad'),
  SiteLink('Cookies', '/?cookies', isCookies: true),
];

/// The shop's profiles (footer's Síguenos column), in order.
const siteSocialLinks = <SiteSocialLink>[
  SiteSocialLink('Instagram', 'https://www.instagram.com/dona_galleta/'),
  SiteSocialLink('Facebook', 'https://www.facebook.com/donagalletashop/'),
];
