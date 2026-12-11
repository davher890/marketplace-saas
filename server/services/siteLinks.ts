// The site's footer links, shared by the standalone pages' footer
// (siteFooterHtml in seo.ts) and the app's (SiteFooter in
// app/lib/widgets/site_footer.dart). One list: shared/site_links.json.
// The app reads it through app/lib/core/site_links.g.dart, written by
// `npm run gen:site-links` (scripts/gen-site-links.ts); a test fails when that
// file is out of date.
import siteLinks from '../../shared/site_links.json';

/** A link in the footer's Información column. */
export type SiteLink = {
  label: string;
  /** Path on this site, e.g. `/nosotros`. */
  path: string;
  /**
   * `cookies`: reopens the analytics cookie banner. In the app it's a button;
   * on the standalone pages a link to the shop (`/?cookies`), which reopens it.
   */
  action?: 'cookies';
};

/** One of the shop's profiles elsewhere, with the name shown in links. */
export type SocialLink = { name: string; url: string };

function checked(data: unknown): { info: SiteLink[]; social: SocialLink[] } {
  const { info, social } = data as { info: SiteLink[]; social: SocialLink[] };
  for (const link of info) {
    if (typeof link.label !== 'string' || !link.label || typeof link.path !== 'string' || !link.path.startsWith('/')) {
      throw new Error(`shared/site_links.json: bad info link ${JSON.stringify(link)}`);
    }
    if (link.action !== undefined && link.action !== 'cookies') {
      throw new Error(`shared/site_links.json: unknown action ${JSON.stringify(link.action)}`);
    }
  }
  for (const link of social) {
    if (typeof link.name !== 'string' || !link.name || typeof link.url !== 'string' || !link.url.startsWith('https://')) {
      throw new Error(`shared/site_links.json: bad social link ${JSON.stringify(link)}`);
    }
  }
  return { info, social };
}

const links = checked(siteLinks);

/** The footer's Información column, in order. */
export const INFO_LINKS: readonly SiteLink[] = links.info;

/** The shop's profiles (footers, schema.org `sameAs`, llms.txt). */
export const SOCIAL_LINKS: readonly SocialLink[] = links.social;

// --- Dart ---------------------------------------------------------------------

export const SITE_LINKS_DART_PATH = 'app/lib/core/site_links.g.dart';

/** A Dart single-quoted string literal. */
function dartString(text: string): string {
  return `'${text.replace(/[\\'$]/g, (c) => `\\${c}`).replace(/\n/g, '\\n')}'`;
}

/** app/lib/core/site_links.g.dart: the same lists as Dart constants. */
export function siteLinksDart(info: readonly SiteLink[] = INFO_LINKS, social: readonly SocialLink[] = SOCIAL_LINKS): string {
  const infoItems = info.map(
    (link) =>
      `  SiteLink(${dartString(link.label)}, ${dartString(link.path)}` +
      `${link.action === 'cookies' ? ', isCookies: true' : ''}),`,
  );
  const socialItems = social.map((link) => `  SiteSocialLink(${dartString(link.name)}, ${dartString(link.url)}),`);
  return [
    '// GENERATED from shared/site_links.json — run npm run gen:site-links',
    '// (scripts/gen-site-links.ts). Do not edit by hand.',
    '',
    '/// A link in the footer\'s Información column.',
    'class SiteLink {',
    '  const SiteLink(this.label, this.path, {this.isCookies = false});',
    '',
    '  final String label;',
    '',
    '  /// Path on this site, e.g. `/nosotros` (`/?cookies` for the cookies link).',
    '  final String path;',
    '',
    '  /// Reopens the analytics cookie banner instead of opening a page.',
    '  final bool isCookies;',
    '}',
    '',
    '/// One of the shop\'s profiles elsewhere, with the name shown in links.',
    'class SiteSocialLink {',
    '  const SiteSocialLink(this.name, this.url);',
    '',
    '  final String name;',
    '  final String url;',
    '}',
    '',
    '/// The footer\'s Información column, in order.',
    'const siteInfoLinks = <SiteLink>[',
    ...infoItems,
    '];',
    '',
    '/// The shop\'s profiles (footer\'s Síguenos column), in order.',
    'const siteSocialLinks = <SiteSocialLink>[',
    ...socialItems,
    '];',
    '',
  ].join('\n');
}
