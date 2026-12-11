import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';

import { ABOUT_PATH, aboutJsonLd, aboutPage } from './about';
import { FAQ_PATH, faqPage } from './faq';
import { PRIVACY_PATH, privacyPage } from './privacy';
import { contactHtml, homePage, llmsTxt, siteFooterHtml, SOCIAL_PROFILES } from './seo';
import { INFO_LINKS, SITE_LINKS_DART_PATH, SOCIAL_LINKS, siteLinksDart } from './siteLinks';

const SITE = 'https://www.example.es';
const SETTINGS = { contact_email: 'hola@example.es', contact_phone: '600 000 000' };
const ROOT = join(__dirname, '..', '..');

test('shared/site_links.json: the Información links in order, with the pages\' own paths', () => {
  assert.deepEqual(
    INFO_LINKS.map((link) => [link.label, link.path, link.action]),
    [
      ['Sobre nosotras', ABOUT_PATH, undefined],
      ['Preguntas frecuentes', FAQ_PATH, undefined],
      ['Política de privacidad', PRIVACY_PATH, undefined],
      ['Cookies', '/?cookies', 'cookies'],
    ],
  );
  assert.deepEqual(SOCIAL_LINKS, [
    { name: 'Instagram', url: 'https://www.instagram.com/dona_galleta/' },
    { name: 'Facebook', url: 'https://www.facebook.com/donagalletashop/' },
  ]);
  assert.deepEqual(SOCIAL_PROFILES, SOCIAL_LINKS.map((link) => link.url));
});

test(`${SITE_LINKS_DART_PATH} is up to date (npm run gen:site-links)`, () => {
  const file = readFileSync(join(ROOT, SITE_LINKS_DART_PATH), 'utf8');
  assert.equal(file, siteLinksDart(), 'Run `npm run gen:site-links` and commit the result');
  assert.match(file, /^\/\/ GENERATED from shared\/site_links\.json — run npm run gen:site-links/);
});

test('siteLinksDart: escapes Dart strings', () => {
  const dart = siteLinksDart([{ label: "Don't $pay \\ me", path: '/x' }], [{ name: 'A', url: 'https://a.es/$b' }]);
  assert.match(dart, /SiteLink\('Don\\'t \\\$pay \\\\ me', '\/x'\),/);
  assert.match(dart, /SiteSocialLink\('A', 'https:\/\/a\.es\/\\\$b'\),/);
});

test('the standalone pages\' footer has exactly the shared Información links, in order', () => {
  const footer = siteFooterHtml(SETTINGS);
  const nav = footer.match(/<nav aria-labelledby="footer-info-heading"><ul>(.*?)<\/ul><\/nav>/)![1];
  const links = [...nav.matchAll(/<li><a href="([^"]*)"[^>]*>([^<]*)<\/a><\/li>/g)].map((m) => [m[1], m[2]]);
  assert.deepEqual(links, [
    ['/nosotros', 'Sobre nosotras'],
    ['/preguntas-frecuentes', 'Preguntas frecuentes'],
    ['/privacidad', 'Política de privacidad'],
    // Opens the shop, which reopens its cookie banner.
    ['/?cookies', 'Cookies'],
  ]);
  // The cookies link is an action on the home page, not a page to crawl
  // (its canonical is `/`); the real pages stay followed.
  assert.match(nav, /<a href="\/\?cookies" rel="nofollow">Cookies<\/a>/);
  assert.equal(nav.match(/nofollow/g)?.length, 1);
  // Same footer, same four links, on every standalone page.
  for (const [page, path] of [
    [aboutPage(SITE, SETTINGS), ABOUT_PATH],
    [faqPage(SITE, { ...SETTINGS, shipping_flat_cents: 500, shipping_madrid_cents: 300, free_shipping_threshold_cents: null }), FAQ_PATH],
    [privacyPage(SITE, SETTINGS), PRIVACY_PATH],
  ] as const) {
    const pageFooter = page.slice(page.indexOf('<footer'));
    assert.equal(pageFooter.match(/<li><a href="(\/nosotros|\/preguntas-frecuentes|\/privacidad|\/\?cookies)"/g)?.length, 4, path);
    assert.match(pageFooter, new RegExp(`<a href="${path}" aria-current="page">`));
    assert.doesNotMatch(pageFooter, /\?cookies" aria-current/);
  }
});

test('the profiles come from the shared list everywhere', () => {
  for (const { name, url } of SOCIAL_LINKS) {
    assert.ok(siteFooterHtml(SETTINGS).includes(`href="${url}"`), name);
    assert.ok(contactHtml(SETTINGS).includes(`<a href="${url}" rel="me">${name}</a>`), name);
    assert.ok(llmsTxt(SITE, []).includes(`- [${name}](${url})`), name);
  }
  const store = homePage(SITE, [], [], undefined).jsonLd![0] as { sameAs: string[] };
  assert.deepEqual(store.sameAs, SOCIAL_LINKS.map((link) => link.url));
  const about = aboutJsonLd(SITE, SETTINGS) as { mainEntity: { sameAs: string[] } };
  assert.deepEqual(about.mainEntity.sameAs, SOCIAL_LINKS.map((link) => link.url));
});

test('the app page\'s fallback footer links the shared pages (the app has its own cookies button)', () => {
  assert.match(
    contactHtml(SETTINGS),
    /<p><a href="\/nosotros">Sobre nosotras<\/a> · <a href="\/preguntas-frecuentes">Preguntas frecuentes<\/a> · <a href="\/privacidad">Política de privacidad<\/a><\/p><\/footer>$/,
  );
  assert.doesNotMatch(contactHtml(SETTINGS), /cookies/i);
});
