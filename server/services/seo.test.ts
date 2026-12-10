import assert from 'node:assert/strict';
import { test } from 'node:test';

import { faqJsonLd, faqPage, faqs } from './faq';

import {
  categoryPage,
  internationalPhone,
  escapeHtml,
  formatPrice,
  homePage,
  indexable,
  notFoundPage,
  pageResponse,
  productPage,
  contactHtml,
  llmsTxt,
  renderPage,
  shippingDetails,
  robotsTxt,
  sitemapXml,
  summary,
  type SeoProduct,
} from './seo';

const SITE = 'https://www.example.es';

const SHELL = `<!DOCTYPE html>
<html>
<head>
  <base href="/">
  <meta name="description" content="Regalos personalizados hechos a mano">
  <title>Doña Galleta</title>
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>`;

const categories = [
  { id: 'nav', parent_id: null, name: 'Navidad', slug: 'navidad', description: null, image_url: null },
  { id: 'bolas', parent_id: 'nav', name: 'Packs bolas', slug: 'packs-bolas', description: null, image_url: null },
  // Its parent is hidden (not in the list), so it isn't browsable.
  { id: 'orphan', parent_id: 'hidden', name: 'Huérfana', slug: 'huerfana', description: null, image_url: null },
];

const product = (over: Partial<SeoProduct> = {}): SeoProduct => ({
  name: 'Lápices con nombre',
  slug: 'lapices-con-nombre',
  description: 'Lapiceros de madera con el nombre de cada invitado.\n\nPerfectos para cumpleaños.',
  base_price_cents: 250,
  updated_at: '2026-11-20T10:00:00Z',
  category_ids: ['bolas'],
  product_variants: [],
  product_images: [{ position: 0, url: 'https://cdn.example/lapices.jpg', storage_path: 'a.jpg' }],
  ...over,
});

test('summary cuts long text at a word and keeps short text', () => {
  assert.equal(summary('  Hola\n mundo  '), 'Hola mundo');
  const long = summary('palabra '.repeat(40), 50);
  assert.ok(long.length <= 50);
  assert.ok(long.endsWith('palabra…'));
});

test('formatPrice uses Spanish format', () => {
  assert.equal(formatPrice(1250).replace(/\s/g, ' '), '12,50 €');
});

test('escapeHtml escapes markup', () => {
  assert.equal(escapeHtml(`<a href="x">'&'</a>`), '&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;');
});

test('product page: title, price, schema.org offer, breadcrumbs', () => {
  const page = productPage(SITE, product(), categories);
  assert.equal(page.title, 'Lápices con nombre · Doña Galleta');
  assert.equal(page.path, '/product/lapices-con-nombre');
  assert.equal(page.image, 'https://cdn.example/lapices.jpg');
  const [ld, crumbs] = page.jsonLd as any[];
  assert.equal(ld['@type'], 'Product');
  assert.deepEqual(ld.offers.price, '2.50');
  assert.equal(ld.offers.priceCurrency, 'EUR');
  assert.deepEqual(
    crumbs.itemListElement.map((i: any) => i.name),
    ['Doña Galleta', 'Packs bolas', 'Lápices con nombre'],
  );
  assert.match(page.body, /<h1>Lápices con nombre<\/h1>/);
  assert.match(page.body, /<p>Perfectos para cumpleaños\.<\/p>/);
});

test('product description formatting: plain text in tags, strong/em/u in the visible HTML', () => {
  const description = '**Lápices** de *madera* con __nombre__ <b>& más</b>\n\nOtro **párrafo**';
  const page = productPage(SITE, product({ description }), categories);
  const plain = 'Lápices de madera con nombre <b>& más</b> Otro párrafo';
  assert.equal(page.description, plain);
  assert.equal((page.jsonLd as any[])[0].description, plain);
  assert.match(
    page.body,
    /<p><strong>Lápices<\/strong> de <em>madera<\/em> con <u>nombre<\/u> &lt;b&gt;&amp; más&lt;\/b&gt;<\/p><p>Otro <strong>párrafo<\/strong><\/p>/,
  );
  const html = renderPage(SHELL, page, SITE);
  assert.doesNotMatch(html, /\*\*|__/);
  assert.match(html, /<meta name="description" content="Lápices de madera con nombre &lt;b&gt;&amp; más&lt;\/b&gt; Otro párrafo">/);
  assert.match(html, /<meta property="og:description" content="Lápices de madera con nombre/);
});

test('product with variants at different prices: "Desde" and an AggregateOffer', () => {
  const page = productPage(
    SITE,
    product({
      product_variants: [
        { name: 'Pack 6', price_cents: 1200, is_active: true, position: 0 },
        { name: 'Pack 12', price_cents: 2000, is_active: true, position: 1 },
        { name: 'Agotado', price_cents: 100, is_active: false, position: 2 },
      ],
    }),
    categories,
  );
  const offers = (page.jsonLd as any[])[0].offers;
  assert.equal(offers['@type'], 'AggregateOffer');
  assert.equal(offers.lowPrice, '12.00');
  assert.equal(offers.highPrice, '20.00');
  assert.match(page.body, /Desde 12,00/);
  assert.match(page.body, /Pack 12/);
  assert.doesNotMatch(page.body, /Agotado/);
  assert.equal(page.meta?.['product:price:amount'], '12.00');
});

test('availability: out of stock only when every active variant has stock 0', () => {
  const variant = (stock: number | null, is_active = true) => ({ name: 'V', price_cents: 100, is_active, position: 0, stock });
  const availability = (variants: ReturnType<typeof variant>[]) =>
    ((productPage(SITE, product({ product_variants: variants }), categories).jsonLd as any[])[0].offers.availability as string);
  assert.equal(availability([variant(0), variant(0, false)]), 'https://schema.org/OutOfStock');
  assert.equal(availability([variant(0), variant(null)]), 'https://schema.org/InStock');
  assert.equal(availability([variant(0), variant(2)]), 'https://schema.org/InStock');
  assert.equal(availability([]), 'https://schema.org/InStock');
});

test('category page lists its products and sub-categories', () => {
  const page = categoryPage(SITE, categories[0], categories, [product()]);
  assert.equal(page.title, 'Navidad · Doña Galleta');
  assert.match(page.body, /href="\/c\/packs-bolas"/);
  assert.match(page.body, /href="\/product\/lapices-con-nombre"/);
  assert.match(page.description, /^Navidad en Doña Galleta, regalos personalizados hechos a mano: lápices con nombre\.$/);
});

test('category page: title for Google, formatted description, product photos', () => {
  const category = {
    ...categories[0],
    seo_title: 'Adornos de Navidad personalizados',
    description: 'Adornos **hechos a mano** con *nombre*.\n\nPara el __árbol__ <b>& más</b>.',
  };
  const page = categoryPage(SITE, category, categories, [
    product({
      product_images: [
        { position: 1, url: 'https://cdn.example/second.jpg', storage_path: 'b.jpg' },
        { position: 0, url: 'https://cdn.example/first.jpg', storage_path: 'a.jpg' },
      ],
    }),
    product({ name: 'Sin foto', slug: 'sin-foto', product_images: [] }),
  ]);
  assert.equal(page.title, 'Adornos de Navidad personalizados · Doña Galleta');
  assert.equal(page.description, 'Adornos hechos a mano con nombre. Para el árbol <b>& más</b>.');
  assert.match(page.body, /<h1>Adornos de Navidad personalizados<\/h1>/);
  assert.match(page.body, /<p>Adornos <strong>hechos a mano<\/strong> con <em>nombre<\/em>\.<\/p><p>Para el <u>árbol<\/u> &lt;b&gt;&amp; más&lt;\/b&gt;\.<\/p>/);
  assert.match(
    page.body,
    /<a href="\/product\/lapices-con-nombre"><img src="https:\/\/cdn\.example\/first\.jpg" alt="Lápices con nombre" width="160" height="160" loading="lazy"/,
  );
  assert.match(page.body, /<a href="\/product\/sin-foto">Sin foto<\/a>/);
  assert.equal(page.image, 'https://cdn.example/first.jpg');
});

test('category page without a title for Google uses the name', () => {
  const page = categoryPage(SITE, { ...categories[0], seo_title: '  ' }, categories, []);
  assert.equal(page.title, 'Navidad · Doña Galleta');
  assert.match(page.body, /<h1>Navidad<\/h1>/);
});

test('home page links visible top categories only', () => {
  const page = homePage(SITE, categories, [product()]);
  assert.match(page.body, /href="\/c\/navidad"/);
  assert.doesNotMatch(page.body, /huerfana/);
});

test('renderPage replaces title and description and adds tags and content', () => {
  const html = renderPage(SHELL, productPage(SITE, product({ name: 'Taza </script><b>' }), categories), SITE);
  assert.equal(html.match(/<title>/g)?.length, 1);
  assert.match(html, /<title>Taza &lt;\/script&gt;&lt;b&gt; · Doña Galleta<\/title>/);
  assert.equal(html.match(/<meta name="description"/g)?.length, 1);
  assert.match(html, /<link rel="canonical" href="https:\/\/www\.example\.es\/product\/lapices-con-nombre">/);
  assert.match(html, /<meta property="og:image" content="https:\/\/cdn\.example\/lapices\.jpg">/);
  assert.match(html, /<meta property="og:type" content="product">/);
  // JSON-LD can't be closed by text inside it.
  assert.doesNotMatch(html, /"name":"Taza <\/script>/);
  assert.match(html, /\\u003c\/script>/);
  // Content before Flutter's script, removed on its first frame.
  assert.ok(html.indexOf('id="dg-seo"') < html.indexOf('flutter_bootstrap.js'));
  assert.match(html, /flutter-first-frame/);
  assert.doesNotMatch(html, /noindex/);
});

test('404 page is noindex', () => {
  const html = renderPage(SHELL, notFoundPage('/product/nope'), SITE);
  assert.match(html, /<meta name="robots" content="noindex">/);
  assert.match(html, /Página no encontrada/);
});

test('robots.txt: production lists the sitemap, previews block everything', () => {
  const production = robotsTxt(SITE, true);
  assert.match(production, /Disallow: \/admin/);
  assert.match(production, /Disallow: \/checkout/);
  assert.match(production, /Sitemap: https:\/\/www\.example\.es\/sitemap\.xml/);
  assert.equal(robotsTxt(SITE, false), 'User-agent: *\nDisallow: /\n');
});

test('sitemap lists home, visible categories and products', () => {
  const xml = sitemapXml(SITE, categories, [product()]);
  assert.match(xml, /<loc>https:\/\/www\.example\.es\/<\/loc><lastmod>2026-11-20<\/lastmod>/);
  assert.match(xml, /\/c\/navidad<\/loc>/);
  assert.match(xml, /\/c\/packs-bolas<\/loc>/);
  assert.doesNotMatch(xml, /huerfana/);
  assert.match(xml, /\/product\/lapices-con-nombre<\/loc><lastmod>2026-11-20<\/lastmod>/);
});

test('sitemap: a category lastmod is its own change or its products', () => {
  const dated = categories.map((c) => ({ ...c, updated_at: c.id === 'nav' ? '2026-12-08T09:00:00Z' : '2026-11-01T00:00:00Z' }));
  const xml = sitemapXml(SITE, dated, [
    product({ updated_at: '2026-11-25T10:00:00Z', category_ids: ['bolas'] }),
    product({ slug: 'otro', updated_at: '2026-12-10T10:00:00Z', category_ids: ['hidden'] }),
  ]);
  // Navidad: its own change (Dec 8) is newer than its sub-category's product (Nov 25).
  assert.match(xml, /\/c\/navidad<\/loc><lastmod>2026-12-08<\/lastmod>/);
  // Packs bolas: its product (Nov 25) is newer than the category (Nov 1).
  assert.match(xml, /\/c\/packs-bolas<\/loc><lastmod>2026-11-25<\/lastmod>/);
  // Home: the newest of everything.
  assert.match(xml, /example\.es\/<\/loc><lastmod>2026-12-10<\/lastmod>/);
  // Without dates, no lastmod (as before).
  assert.match(sitemapXml(SITE, categories, []), /\/c\/navidad<\/loc><\/url>/);
});

test('pageResponse: never serves another page or a redirect as the app', async (t) => {
  let reply = () => new Response('<html>Log in</html>', { status: 200 });
  t.mock.method(globalThis, 'fetch', async (_url: unknown, init: RequestInit) => {
    assert.equal(init.redirect, 'manual');
    return reply();
  });
  const request = new Request('https://preview.example/api?__path=seo/home');
  const page = async () => notFoundPage('/x');

  // A login page (or a redirect to one) is refused, and not kept.
  assert.equal((await pageResponse(request, '/x', page)).status, 503);
  reply = () => new Response(null, { status: 307, headers: { location: 'https://example.com/login' } });
  assert.equal((await pageResponse(request, '/x', page)).status, 503);

  reply = () => new Response(SHELL, { status: 200 });
  const response = await pageResponse(request, '/x', page);
  assert.equal(response.status, 404);
  assert.match(await response.text(), /Página no encontrada/);
});

test('indexable: only the SITE_URL host', (t) => {
  const saved = { SITE_URL: process.env.SITE_URL };
  t.after(() => {
    for (const [key, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });
  process.env.SITE_URL = 'https://www.example.es';
  assert.equal(indexable(new Request('https://www.example.es/robots.txt')), true);
  assert.equal(indexable(new Request('https://dona-galleta.acme.workers.dev/robots.txt')), false);
  delete process.env.SITE_URL;
  assert.equal(indexable(new Request('https://www.example.es/robots.txt')), false);
});

const SETTINGS = {
  contact_email: 'hola@example.es',
  contact_phone: '600 000 000',
  shipping_flat_cents: 495,
  shipping_madrid_cents: null,
  free_shipping_threshold_cents: 5000,
};

test('home page Store has contact details, Spain and the Instagram profile', () => {
  const store = (homePage(SITE, categories, [product()], SETTINGS).jsonLd as any[])[0];
  assert.equal(store.email, 'hola@example.es');
  assert.equal(store.telephone, '+34 600 000 000');
  assert.deepEqual(store.areaServed, { '@type': 'Country', name: 'ES' });
  assert.deepEqual(store.sameAs, ['https://www.instagram.com/dona_galleta/']);
});

test('shipping in the offer: flat rate, free from the threshold', () => {
  assert.equal((shippingDetails(SETTINGS, 1000) as any).shippingRate.value, '4.95');
  assert.equal((shippingDetails(SETTINGS, 5000) as any).shippingRate.value, '0.00');
  assert.equal((shippingDetails({ ...SETTINGS, free_shipping_threshold_cents: null }, 9999) as any).shippingRate.value, '4.95');
  const offers = (productPage(SITE, product(), categories, SETTINGS).jsonLd as any[])[0].offers;
  assert.equal(offers.shippingDetails.shippingDestination.addressCountry, 'ES');
});

const FULL_SETTINGS = { ...SETTINGS, shipping_madrid_cents: 500 };

test('home page has a keyword H1, its own text and three questions', () => {
  const page = homePage(SITE, categories, [product()], FULL_SETTINGS);
  assert.match(page.body, /^<h1>Regalos personalizados hechos a mano<\/h1>/);
  assert.equal(page.body.match(/<h3>/g)?.length, 3);
  assert.match(page.body, /href="\/preguntas-frecuentes"/);
});

test('FAQ answers follow the shipping settings', () => {
  const shipping = faqs(FULL_SETTINGS).find((f) => f.question === '¿Cuánto cuesta el envío?')!;
  assert.match(shipping.text, /5,00\s€ a la provincia de Madrid y 4,95\s€ al resto de España/);
  assert.match(shipping.text, /A partir de 50,00\s€/);
  const noMadrid = faqs({ ...FULL_SETTINGS, shipping_madrid_cents: null, free_shipping_threshold_cents: null });
  assert.equal(
    noMadrid.find((f) => f.question === '¿Cuánto cuesta el envío?')!.text,
    'El envío cuesta 4,95\u00a0€ a cualquier punto de España.',
  );
});

test('FAQ page: FAQPage JSON-LD matching the visible questions, canonical, lang', () => {
  const html = faqPage(SITE, FULL_SETTINGS);
  assert.match(html, /<html lang="es">/);
  assert.match(html, /<link rel="canonical" href="https:\/\/www\.example\.es\/preguntas-frecuentes">/);
  const ld = JSON.parse(html.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)![1]);
  assert.equal(ld['@type'], 'FAQPage');
  assert.equal(ld.mainEntity.length, faqs(FULL_SETTINGS).length);
  for (const q of ld.mainEntity) assert.ok(html.includes(`<h2>${q.name}</h2>`), q.name);
  assert.match(html, /mailto:hola@example\.es/);
  assert.deepEqual(faqJsonLd([]), { '@context': 'https://schema.org', '@type': 'FAQPage', mainEntity: [] });
});

test('every page gets the contact footer; the sitemap lists the FAQ', () => {
  const html = renderPage(SHELL, productPage(SITE, product(), categories), SITE, SETTINGS);
  assert.match(html, /<footer>.*mailto:hola@example\.es.*tel:600000000.*instagram\.com\/dona_galleta/s);
  assert.doesNotMatch(contactHtml({ contact_email: null, contact_phone: null }), /mailto|tel:/);
  assert.match(sitemapXml(SITE, categories, []), /<loc>https:\/\/www\.example\.es\/preguntas-frecuentes<\/loc>/);
});

test('llms.txt describes the shop and links categories and the FAQ', () => {
  const text = llmsTxt(SITE, categories, FULL_SETTINGS);
  assert.match(text, /^# Doña Galleta\n\n> /);
  assert.match(text, /- \[Navidad\]\(https:\/\/www\.example\.es\/c\/navidad\)/);
  assert.match(text, /\[Preguntas frecuentes\]\(https:\/\/www\.example\.es\/preguntas-frecuentes\)/);
  assert.match(text, /Contacto: hola@example\.es · 600 000 000/);
  assert.doesNotMatch(text, /huerfana/);
});

test('product title for Google and SKU', () => {
  const variant = { name: 'Default', price_cents: null, is_active: true, position: 0 };
  const titled = productPage(SITE, product({ id: 'p-1', seo_title: ' Lápices personalizados con nombre ' }), categories);
  assert.equal(titled.title, 'Lápices personalizados con nombre · Doña Galleta');
  assert.equal(productPage(SITE, product({ seo_title: '' }), categories).title, 'Lápices con nombre · Doña Galleta');
  const sku = (over: Partial<SeoProduct>) => (productPage(SITE, product(over), categories).jsonLd as any[])[0].sku;
  // One variant with a code: that code; otherwise the product's id.
  assert.equal(sku({ id: 'p-1', product_variants: [{ ...variant, sku: 'LAP-01' }] }), 'LAP-01');
  assert.equal(sku({ id: 'p-1', product_variants: [{ ...variant, sku: ' ' }] }), 'p-1');
  assert.equal(sku({ id: 'p-1', product_variants: [{ ...variant, sku: 'A' }, { ...variant, sku: 'B', position: 1 }] }), 'p-1');
});

test('internationalPhone adds +34 to Spanish numbers only', () => {
  assert.equal(internationalPhone('676 00 35 63'), '+34 676 00 35 63');
  assert.equal(internationalPhone('912345678'), '+34 912345678');
  assert.equal(internationalPhone('+34 676 00 35 63'), '+34 676 00 35 63');
  assert.equal(internationalPhone('123'), '123');
  assert.equal(internationalPhone('  '), undefined);
  assert.equal(internationalPhone(null), undefined);
});
