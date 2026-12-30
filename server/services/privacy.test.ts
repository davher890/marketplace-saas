import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { test } from 'node:test';

import { FALLBACK_CONTACT_EMAIL, PRIVACY_DESCRIPTION, PRIVACY_PATH, PRIVACY_SECTIONS, PRIVACY_UPDATED, privacyEmail, privacyJsonLd, privacyPage } from './privacy';
import { llmsTxt, robotsTxt, siteFooterHtml, sitemapXml } from './seo';

const SITE = 'https://www.example.es';
const SETTINGS = { contact_email: 'hola@example.es', contact_phone: '+34 600 000 000' };

test('privacy page: same shell as the other standalone pages, with the shared footer', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.ok(page.includes(siteFooterHtml(SETTINGS, PRIVACY_PATH)));
  assert.match(page, /<header class="site-header"><a class="wordmark" href="\/">Doña Galleta<\/a><\/header>/);
  assert.match(page, /family=Amatic\+SC:wght@700&family=Raleway:wght@400;500;600;700&family=Sacramento/);
  assert.match(page, /body::before \{ background: linear-gradient\(var\(--sage\)/);
  assert.match(page, /<link rel="canonical" href="https:\/\/www\.example\.es\/privacidad">/);
  assert.match(page, /<meta property="og:url" content="https:\/\/www\.example\.es\/privacidad">/);
  assert.match(page, /<title>Política de privacidad · Doña Galleta<\/title>/);
  assert.ok(page.includes(`<meta name="description" content="${PRIVACY_DESCRIPTION}">`));
  assert.ok(page.includes(`<meta property="og:description" content="${PRIVACY_DESCRIPTION}">`));
  assert.equal(
    PRIVACY_DESCRIPTION,
    'Qué datos personales recoge Doña Galleta en su tienda online y su app, para qué los usa, cuánto tiempo los guarda, qué cookies usa y cómo ejercer tus derechos.',
  );
  assert.ok(PRIVACY_DESCRIPTION.length <= 160, `${PRIVACY_DESCRIPTION.length} characters`);
  // No system or fallback fonts the brand doesn't use.
  assert.doesNotMatch(page, /-apple-system|Segoe UI|Roboto|Arial|Helvetica|Inter\b/);
});

test('privacy page: the footer marks the privacy link as the current page', () => {
  const footer = privacyPage(SITE, SETTINGS).split('<footer class="site-footer">')[1];
  assert.equal(footer.match(/aria-current/g)?.length, 1);
  assert.match(footer, /<a href="\/privacidad" aria-current="page">Política de privacidad<\/a>/);
});

test('privacy page: email and phone come from the settings, also in the account deletion link', () => {
  const main = privacyPage(SITE, SETTINGS).split('<footer')[0];
  assert.doesNotMatch(main, /donagalletashop|676 00 35 63/);
  assert.match(main, /<li><strong>Email:<\/strong> <a href="mailto:hola@example\.es">hola@example\.es<\/a><\/li>/);
  assert.match(main, /<li><strong>Teléfono:<\/strong> <a href="tel:\+34600000000">\+34 600 000 000<\/a><\/li>/);
  assert.match(main, /<a href="mailto:hola@example\.es\?subject=Eliminar%20mi%20cuenta">hola@example\.es<\/a>/);
  assert.equal(main.match(/href="mailto:hola@example\.es"/g)?.length, 2);
});

test('privacy page: the settings are escaped', () => {
  const page = privacyPage(SITE, { contact_email: 'a"b<i>@x.es', contact_phone: '600 <b>1</b>' });
  assert.doesNotMatch(page, /<i>|<b>1/);
  assert.match(page, /href="mailto:a&quot;b&lt;i&gt;@x\.es\?subject=Eliminar%20mi%20cuenta">a&quot;b&lt;i&gt;@x\.es<\/a>/);
  assert.match(page, /600 &lt;b&gt;1&lt;\/b&gt;/);
});

test('privacy page: no email in the settings falls back to the published one; no phone leaves its line out', () => {
  for (const contact_email of [null, '', '  ']) {
    assert.equal(privacyEmail({ contact_email, contact_phone: null }), FALLBACK_CONTACT_EMAIL);
  }
  const main = privacyPage(SITE, { contact_email: null, contact_phone: null }).split('<footer')[0];
  assert.match(main, new RegExp(`<a href="mailto:${FALLBACK_CONTACT_EMAIL}">`));
  assert.match(main, new RegExp(`<a href="mailto:${FALLBACK_CONTACT_EMAIL}\\?subject=Eliminar%20mi%20cuenta">`));
  assert.doesNotMatch(main, /Teléfono:/);
  assert.doesNotMatch(main, /href="tel:/);
});

test('privacy page: the policy text, anchors and date are kept', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.match(page, /<h2 id="cookies">Cookies<\/h2>/);
  assert.match(page, /<h2 id="eliminar-cuenta">Cómo eliminar tu cuenta<\/h2>/);
  assert.match(page, /<a href="#cookies">Cookies<\/a>/);
  assert.match(page, /Última actualización: <time datetime="2026-12-30">30 de diciembre de 2026<\/time>/);
  const headings = [...page.split('<footer')[0].matchAll(/<h2[^>]*>([^<]*)<\/h2>/g)].map((m) => m[1]);
  assert.deepEqual(headings, [
    'Quién es el responsable',
    'Qué datos recogemos',
    'Para qué los usamos y con qué base legal',
    'Cuánto tiempo los guardamos',
    'Quién nos ayuda a tratarlos',
    'Cookies',
    'Tus derechos',
    'Cómo eliminar tu cuenta',
    'Cambios en esta política',
  ]);
  assert.match(page, /<code>_ga<\/code>, <code>_ga_&lt;id&gt;<\/code> \(Google Analytics\)/);
  assert.match(page, /<a href="https:\/\/www\.aepd\.es">Agencia Española de Protección de Datos<\/a>/);
});

test('privacy page: tables scroll sideways on phones, with column headers', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.equal(page.match(/<div class="table-wrap" role="region" aria-label="[^"]+" tabindex="0">/g)?.length, 2);
  assert.match(page, /\.table-wrap \{ overflow-x: auto;/);
  assert.match(page, /<th scope="col">Cuándo<\/th><th scope="col">Datos<\/th>/);
  assert.match(page, /<th scope="col">Cookie<\/th><th scope="col">Para qué<\/th><th scope="col">Duración<\/th>/);
});

test('privacy page: each table row has a row header and labelled cells, which stack on phones', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.match(page, /<tr><th scope="row">Al crear tu cuenta<\/th><td data-label="Datos">Email, contraseña/);
  assert.match(page, /<td data-label="Para qué">Distinguir visitas[\s\S]*?<\/td><td data-label="Duración">2 años<\/td><\/tr>/);
  assert.equal(page.match(/<th scope="row">/g)?.length, 8);
  assert.match(page, /@media screen and \(max-width: 599px\) \{\s*\.table-wrap \{ overflow: visible;/);
  assert.match(page, /content: attr\(data-label\) \/ "";/);
});

test('privacy page: the contact links are 44 px tall on touch screens', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.match(page, /<h2 id="responsable">Quién es el responsable<\/h2>\s*<ul class="contact">/);
  assert.match(page, /@media \(pointer: coarse\) \{[^}]*\}\s*\.policy \.contact a \{[^}]*min-height: 44px;/);
});

test('privacy page: only the palette colours, one h1 and no skipped heading levels', () => {
  const page = privacyPage(SITE, SETTINGS);
  const hexes = new Set(page.match(/#[0-9A-Fa-f]{3,8}\b/g));
  assert.deepEqual([...hexes].sort(), ['#251E1B', '#37453B', '#3E2717', '#493C36', '#A5848D', '#B9C9BE', '#DCE5DF', '#EEE4E0', '#FFFFFF']);
  assert.doesNotMatch(page, /#fff\b|#C9D5CD/i);
  const levels = [...page.matchAll(/<h([1-6])[\s>]/g)].map((m) => Number(m[1]));
  assert.equal(levels.filter((level) => level === 1).length, 1);
  assert.equal(levels[0], 1);
  levels.forEach((level, i) => i && assert.ok(level <= levels[i - 1] + 1, `h${levels[i - 1]} then h${level}`));
});

test('the old static privacy page is gone: the Worker is its only source', () => {
  assert.equal(existsSync('app/web/privacidad.html'), false);
});

test('privacy page: indexable, with share-card metadata and WebPage JSON-LD', () => {
  const page = privacyPage(SITE, SETTINGS);
  const head = page.split('</head>')[0];
  // Listed in the sitemap, so it must not ask to be left out.
  assert.doesNotMatch(head, /noindex/);
  assert.equal(head.match(/<link rel="canonical"/g)?.length, 1);
  assert.match(head, /<meta property="og:image" content="https:\/\/www\.example\.es\/icons\/Icon-512\.png">/);
  assert.match(head, /<meta property="og:image:width" content="512">/);
  assert.match(head, /<meta property="og:image:alt" content="Logotipo de Doña Galleta">/);
  assert.match(head, /<meta name="twitter:card" content="summary">/);
  const ld: Record<string, unknown> = JSON.parse(head.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)![1]);
  assert.deepEqual(ld, privacyJsonLd(SITE));
  assert.equal(ld['@type'], 'WebPage');
  assert.equal(ld.url, `${SITE}${PRIVACY_PATH}`);
  assert.equal(ld.dateModified, PRIVACY_UPDATED);
  assert.equal(ld.description, PRIVACY_DESCRIPTION);
  assert.deepEqual(ld.publisher, { '@id': `${SITE}/#store` });
});

test('privacy page: in the sitemap (with its update date) and llms.txt, not blocked by robots.txt', () => {
  assert.match(
    sitemapXml(SITE, [], []),
    /<url><loc>https:\/\/www\.example\.es\/privacidad<\/loc><lastmod>2026-12-30<\/lastmod><\/url>/,
  );
  assert.match(llmsTxt(SITE, []), /- \[Política de privacidad\]\(https:\/\/www\.example\.es\/privacidad\)\n/);
  assert.doesNotMatch(robotsTxt(SITE, true), /privacidad/);
});

test('privacy page: every section has a stable id and a link in the contents list', () => {
  const main = privacyPage(SITE, SETTINGS).split('<footer')[0];
  const ids = [...main.matchAll(/<h2 id="([a-z-]+)">/g)].map((m) => m[1]);
  assert.deepEqual(ids, [
    'responsable', 'datos-que-recogemos', 'finalidad-y-base-legal', 'conservacion', 'proveedores',
    'cookies', 'tus-derechos', 'eliminar-cuenta', 'cambios',
  ]);
  assert.equal(main.match(/<h2[\s>]/g)?.length, PRIVACY_SECTIONS.length);
  const nav = main.match(/<nav class="toc" aria-labelledby="toc-label">([\s\S]*?)<\/nav>/)?.[1] ?? '';
  assert.match(nav, /<p class="toc-label" id="toc-label">En esta página<\/p>/);
  assert.doesNotMatch(nav, /<h\d/);
  assert.deepEqual([...nav.matchAll(/href="#([^"]+)"/g)].map((m) => m[1]), ids);
  // Each entry is its section's full heading, from the same list.
  const headings = [...main.matchAll(/<h2 id="[a-z-]+">([^<]*)<\/h2>/g)].map((m) => m[1]);
  assert.deepEqual([...nav.matchAll(/<a href="#[^"]+">([^<]*)<\/a>/g)].map((m) => m[1]), headings);
  assert.deepEqual(headings, PRIVACY_SECTIONS.map((s) => s.title));
  assert.match(nav, /<ol>[\s\S]*<\/ol>/);
  // The contents list comes right after the intro, inside the sheet.
  assert.match(main, /derechos tienes sobre ellos\.<\/p>\s*<nav class="toc"/);
});

test('privacy page: the contents labels are 44 px tall on touch screens', () => {
  const page = privacyPage(SITE, SETTINGS);
  assert.match(page, /@media \(pointer: coarse\) \{ \.toc a \{ min-height: 44px; \} \}/);
  // Two columns, read downwards, only once the sheet is wide enough.
  assert.match(page, /@media \(min-width: 700px\) \{\s*\.policy \.toc ol \{ grid-template-columns: 1fr 1fr; grid-template-rows: repeat\(5, auto\); grid-auto-flow: column;/);
});

test('privacy page: printing leaves just the policy, ink on white, rows unbroken', () => {
  const print = privacyPage(SITE, SETTINGS).split('@media print {')[1]?.split('</style>')[0] ?? '';
  assert.match(print, /body::before, body::after, \.policy::before, \.toc, \.back, \.site-footer \{ display: none; \}/);
  assert.match(print, /html, body \{ background: var\(--surface\); \}/);
  assert.match(print, /\.table-wrap tr \{ break-inside: avoid; \}/);
  assert.match(print, /\.policy h2 \{ break-after: avoid; \}/);
});

test('privacy page: birth date, promotional emails, their proof and how to withdraw', () => {
  const page = privacyPage(SITE, SETTINGS).replace(/\s+/g, ' ');
  assert.match(page, /Nombre, teléfono y fecha de nacimiento \(opcional\)/);
  assert.match(page, /<strong>Enviarte novedades y ofertas por email<\/strong>\. Base legal: tu consentimiento/);
  // Both ways of accepting: the question at sign up and checkout, and the checkbox in "Mi perfil".
  assert.match(page, /al responder «Sí, quiero» cuando creas tu cuenta o haces un pedido \(no hay ninguna respuesta elegida de antemano\) o al marcar la casilla en <em>Mi perfil<\/em> \(nunca viene marcada\)/);
  assert.match(page, /por email, si respondiste «Sí, quiero» o marcaste la casilla, o por notificación/);
  assert.match(page, /tres años después de eliminarla/);
  assert.match(page, /<strong>Resend<\/strong>: envío de los emails de tus pedidos y, si lo aceptas, de los de novedades y ofertas/);
  assert.match(page, /puedes retirar tu consentimiento cuando quieras con el enlace para darte de baja/);
  assert.match(page, /guardamos solo el justificante de ese permiso durante tres años/);
  assert.doesNotMatch(page, /Solo te enviamos novedades de la tienda por notificación/);
});
