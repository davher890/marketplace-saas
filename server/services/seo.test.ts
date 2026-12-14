import assert from 'node:assert/strict';
import { test } from 'node:test';

import { ABOUT_PATH, aboutJsonLd, aboutPage, TEAM } from './about';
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
  siteFooterHtml,
  SOCIAL_PROFILES,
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
  // WhatsApp and the like describe the photo with the product's name.
  assert.match(html, /<meta property="og:image:alt" content="Taza &lt;\/script&gt;&lt;b&gt;">/);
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

test('home page Store has contact details, Spain and the social profiles', () => {
  const store = (homePage(SITE, categories, [product()], SETTINGS).jsonLd as any[])[0];
  assert.equal(store.email, 'hola@example.es');
  assert.equal(store.telephone, '+34 600 000 000');
  assert.deepEqual(store.areaServed, { '@type': 'Country', name: 'ES' });
  assert.deepEqual(store.sameAs, ['https://www.instagram.com/dona_galleta/', 'https://www.facebook.com/donagalletashop/']);
  assert.equal(store['@id'], 'https://www.example.es/#store');
});

test('shipping in the offer: flat rate, free from the threshold', () => {
  assert.equal((shippingDetails(SETTINGS, 1000) as any)[0].shippingRate.value, '4.95');
  assert.equal((shippingDetails(SETTINGS, 5000) as any)[0].shippingRate.value, '0.00');
  assert.equal((shippingDetails({ ...SETTINGS, free_shipping_threshold_cents: null }, 9999) as any)[0].shippingRate.value, '4.95');
  const offers = (productPage(SITE, product(), categories, SETTINGS).jsonLd as any[])[0].offers;
  assert.equal(offers.shippingDetails[0].shippingDestination.addressCountry, 'ES');
});

test('shipping in the offer: peninsula only, no standard shipping to the islands, Ceuta and Melilla', () => {
  const details = shippingDetails(SETTINGS, 1000) as any[];
  assert.equal(details.length, 2);
  assert.deepEqual(details[0].shippingDestination, { '@type': 'DefinedRegion', addressCountry: 'ES' });
  assert.equal(details[0].doesNotShip, undefined);
  assert.deepEqual(details[1], {
    '@type': 'OfferShippingDetails',
    doesNotShip: true,
    shippingDestination: { '@type': 'DefinedRegion', addressCountry: 'ES', postalCodePrefix: ['07', '35', '38', '51', '52'] },
  });
  // The same on a product with several prices.
  const variants = [
    { name: 'A', price_cents: 100, is_active: true, position: 0 },
    { name: 'B', price_cents: 200, is_active: true, position: 1 },
  ];
  const offers = (productPage(SITE, product({ product_variants: variants }), categories, SETTINGS).jsonLd as any[])[0].offers;
  assert.equal(offers.shippingDetails[1].doesNotShip, true);
});

test('home texts promise the peninsula, not all of Spain', () => {
  const page = homePage(SITE, categories, [product()], SETTINGS);
  assert.match(page.description, /Envíos a toda la península\.$/);
  assert.match(page.body, /Enviamos a toda la península, o puedes recogerlo en la tienda/);
  assert.match(llmsTxt(SITE, categories, SETTINGS), /> .*Envíos a toda la península\./);
  // The FAQ's own question title ("¿Hacéis envíos a toda España?") is approved as is.
  assert.doesNotMatch(page.description + page.body.split('<h2>Preguntas frecuentes</h2>')[0], /toda España/);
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
  assert.match(shipping.text, /5,00\s€ a la provincia de Madrid y 4,95\s€ al resto de la península/);
  assert.match(shipping.text, /A partir de 50,00\s€/);
  const noMadrid = faqs({ ...FULL_SETTINGS, shipping_madrid_cents: null, free_shipping_threshold_cents: null });
  assert.equal(
    noMadrid.find((f) => f.question === '¿Cuánto cuesta el envío?')!.text,
    'El envío cuesta 4,95\u00a0€ a cualquier punto de la península.',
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
  assert.match(html, /<footer>.*mailto:hola@example\.es.*tel:600000000.*instagram\.com\/dona_galleta.*facebook\.com\/donagalletashop/s);
  assert.match(html, /<a href="https:\/\/www\.facebook\.com\/donagalletashop\/" rel="me">Facebook<\/a>/);
  assert.match(html, /<a href="\/nosotros">Sobre nosotras<\/a> · <a href="\/preguntas-frecuentes">/);
  assert.doesNotMatch(contactHtml({ contact_email: null, contact_phone: null }), /mailto|tel:/);
  // The shop's own profiles, marked as such (like the standalone pages' footer).
  for (const url of SOCIAL_PROFILES) assert.ok(contactHtml(SETTINGS).includes(`<a href="${url}" rel="me">`));
  assert.match(sitemapXml(SITE, categories, []), /<loc>https:\/\/www\.example\.es\/preguntas-frecuentes<\/loc>/);
});

test('llms.txt describes the shop and links categories and the FAQ', () => {
  const text = llmsTxt(SITE, categories, FULL_SETTINGS);
  assert.match(text, /^# Doña Galleta\n\n> /);
  assert.match(text, /- \[Navidad\]\(https:\/\/www\.example\.es\/c\/navidad\)/);
  assert.match(text, /\[Preguntas frecuentes\]\(https:\/\/www\.example\.es\/preguntas-frecuentes\)/);
  assert.match(text, /- \[Sobre nosotras\]\(https:\/\/www\.example\.es\/nosotros\): /);
  assert.match(text, /- \[Facebook\]\(https:\/\/www\.facebook\.com\/donagalletashop\/\)/);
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

test('return policy: none for personalised products, 7 days by mail otherwise', () => {
  const policy = (over: Partial<SeoProduct>) => (productPage(SITE, product(over), categories).jsonLd as any[])[0].offers.hasMerchantReturnPolicy;
  assert.deepEqual(policy({ is_customizable: true }), {
    '@type': 'MerchantReturnPolicy',
    applicableCountry: 'ES',
    returnPolicyCountry: 'ES',
    returnPolicyCategory: 'https://schema.org/MerchantReturnNotPermitted',
  });
  const finite = {
    '@type': 'MerchantReturnPolicy',
    applicableCountry: 'ES',
    returnPolicyCountry: 'ES',
    returnPolicyCategory: 'https://schema.org/MerchantReturnFiniteReturnWindow',
    merchantReturnDays: 7,
    returnFees: 'https://schema.org/ReturnFeesCustomerResponsibility',
    returnMethod: 'https://schema.org/ReturnByMail',
  };
  assert.deepEqual(policy({ is_customizable: false }), finite);
  assert.deepEqual(policy({}), finite);
  // Also on AggregateOffers.
  const variants = [
    { name: 'A', price_cents: 100, is_active: true, position: 0 },
    { name: 'B', price_cents: 200, is_active: true, position: 1 },
  ];
  const offers = (productPage(SITE, product({ is_customizable: true, product_variants: variants }), categories, SETTINGS).jsonLd as any[])[0].offers;
  assert.equal(offers['@type'], 'AggregateOffer');
  assert.equal(offers.hasMerchantReturnPolicy.returnPolicyCategory, 'https://schema.org/MerchantReturnNotPermitted');
});

test('FAQ: shipping area, delivery time, returns (shop email) and damaged orders, before the last question', () => {
  const list = faqs(FULL_SETTINGS);
  const questions = list.map((f) => f.question);
  assert.equal(list[0].text.startsWith('Sí, a toda la península. Para Baleares, Canarias, Ceuta y Melilla, consúltanos'), true);
  assert.equal(questions.indexOf('¿Cuánto tarda en llegar mi pedido?'), questions.indexOf('¿Cuánto cuesta el envío?') + 1);
  assert.deepEqual(questions.slice(-3), [
    '¿Puedo cambiar o devolver mi pedido?',
    '¿Qué hago si mi pedido llega dañado o con un error?',
    '¿Tienes otra pregunta?',
  ]);
  const returns = list.find((f) => f.question === '¿Puedo cambiar o devolver mi pedido?')!;
  assert.match(returns.text, /avísanos antes por email a hola@example\.es, el producto debe estar como llegó/);
  assert.match(returns.html, /por email a <a href="mailto:hola@example\.es">hola@example\.es<\/a>, el producto/);
  assert.doesNotMatch(returns.text, /donagalletashop@gmail\.com/);
  const noEmail = faqs({ ...FULL_SETTINGS, contact_email: null }).find((f) => f.question === returns.question)!;
  assert.match(noEmail.text, /avísanos antes, el producto/);
  assert.doesNotMatch(noEmail.html, /mailto/);
  assert.match(list.find((f) => f.question === '¿Cuánto tarda en llegar mi pedido?')!.text, /entre 3 y 7 días laborables/);
  // The page's JSON-LD answers are the visible text, link included.
  const html = faqPage(SITE, FULL_SETTINGS);
  const ld = JSON.parse(html.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)![1]);
  assert.deepEqual(
    ld.mainEntity.map((q: any) => q.acceptedAnswer.text),
    list.map((f) => f.text),
  );
  for (const faq of list) assert.ok(html.includes(`<p>${faq.html}</p>`), faq.question);
  assert.match(html, /<a href="\/nosotros">Sobre nosotras<\/a>/);
});

test('about page: title, canonical, content, photos and footer', () => {
  const html = aboutPage(SITE, SETTINGS);
  assert.match(html, /<html lang="es">/);
  assert.equal(html.match(/<title>(.*?)<\/title>/)![1], 'Sobre nosotras · Doña Galleta, regalos hechos a mano');
  assert.match(html, /<meta property="og:title" content="Sobre nosotras · Doña Galleta, regalos hechos a mano">/);
  assert.match(html, /<link rel="canonical" href="https:\/\/www\.example\.es\/nosotros">/);
  // Shared links show the logo: the 1600×223 banner is too short for Facebook (200 px minimum).
  assert.match(html, /<meta property="og:image" content="https:\/\/www\.example\.es\/icons\/Icon-512\.png">/);
  assert.match(html, /<meta property="og:image:width" content="512">\s*<meta property="og:image:height" content="512">/);
  assert.match(html, /<meta name="twitter:card" content="summary">/);
  assert.doesNotMatch(html, /og:image" content="[^"]*cabecera/);
  assert.match(html, /<meta property="og:type" content="website">/);
  const description = html.match(/<meta name="description" content="([^"]*)">/)![1];
  assert.ok(description.length >= 120 && description.length <= 160, description);
  assert.equal(html.match(/<h1>/g)?.length, 1);
  assert.match(html, /<h1>Sobre nosotras<\/h1>/);
  assert.match(html, /Siempre en busca de inspiración/);
  for (const h2 of ['Nuestra historia: de una chispa de ilusión a tu casa', 'Cómo trabajamos', 'Lo que nos importa', 'El equipo']) {
    assert.ok(html.includes(`>${h2}</h2>`), h2);
  }
  assert.match(html, /en 3 a 7 días laborables/);
  assert.match(html, /<strong>Cercanía\.<\/strong> No hay dos familias iguales/);
  assert.match(html, /Gracias por dejarnos formar parte de vuestros mejores recuerdos\./);
  // Photos: sizes set (no layout shift); the banner loads first, the portraits lazily.
  assert.match(html, /<img src="\/nosotros\/cabecera\.jpg" alt="[^"]+" width="1600" height="223" fetchpriority="high">/);
  assert.match(html, /<img src="\/nosotros\/ruth-gallego\.jpg" alt="Retrato de Ruth Gallego[^"]*" width="600" height="700" loading="lazy"/);
  assert.match(html, /<img src="\/nosotros\/henar-sanz\.jpg" alt="Retrato de Henar Sanz[^"]*" width="600" height="699" loading="lazy"/);
  assert.match(html, /Ruth Gallego<\/strong><span class="member-role">Fundadora y producción/);
  assert.match(html, /Henar Sanz<\/strong><span class="member-role">Diseño y cocreación/);
  assert.match(html, /<p class="back"><a href="\/">Ver la tienda<\/a><\/p>/);
  assert.match(html, /<footer class="site-footer">.*mailto:hola@example\.es.*tel:600000000.*href="\/nosotros".*Instagram.*Facebook/s);
});

test('about page JSON-LD: AboutPage about the Store, with founder and team', () => {
  const html = aboutPage(SITE, SETTINGS);
  const scripts = [...html.matchAll(/<script type="application\/ld\+json">(.*?)<\/script>/gs)];
  assert.equal(scripts.length, 1);
  const ld = JSON.parse(scripts[0][1]);
  assert.deepEqual(ld, JSON.parse(JSON.stringify(aboutJsonLd(SITE, SETTINGS))));
  assert.equal(ld['@context'], 'https://schema.org');
  assert.equal(ld['@type'], 'AboutPage');
  assert.equal(ld.url, `${SITE}${ABOUT_PATH}`);
  const store = ld.mainEntity;
  assert.equal(store['@type'], 'Store');
  assert.equal(store['@id'], 'https://www.example.es/#store');
  assert.equal(store.name, 'Doña Galleta');
  assert.equal(store.url, 'https://www.example.es/');
  assert.equal(store.logo, 'https://www.example.es/icons/Icon-512.png');
  assert.equal(store.email, 'hola@example.es');
  assert.equal(store.telephone, '+34 600 000 000');
  assert.deepEqual(store.sameAs, ['https://www.instagram.com/dona_galleta/', 'https://www.facebook.com/donagalletashop/']);
  assert.deepEqual(store.founder, {
    '@type': 'Person',
    '@id': 'https://www.example.es/nosotros#ruth-gallego',
    name: 'Ruth Gallego',
    jobTitle: 'Fundadora y producción',
    image: 'https://www.example.es/nosotros/ruth-gallego.jpg',
  });
  assert.deepEqual(
    store.employee.map((p: any) => [p['@type'], p.name, p.jobTitle]),
    [
      ['Person', 'Ruth Gallego', 'Fundadora y producción'],
      ['Person', 'Henar Sanz', 'Diseño y cocreación'],
    ],
  );
  assert.equal(store.employee[0]['@id'], store.founder['@id']);
  assert.equal(store.employee[1]['@id'], 'https://www.example.es/nosotros#henar-sanz');
  assert.equal(TEAM.length, 2);
  // Without contact details: no empty fields.
  const bare = aboutJsonLd(SITE, { contact_email: null, contact_phone: null }) as any;
  assert.equal(JSON.parse(JSON.stringify(bare)).mainEntity.email, undefined);
});

test('the sitemap lists the about page', () => {
  assert.match(sitemapXml(SITE, categories, []), /<loc>https:\/\/www\.example\.es\/nosotros<\/loc>/);
});

test('shipping details: delivery time matches the FAQ (3-7 working days + 24-48 h)', () => {
  const time = (shippingDetails(SETTINGS, 1000) as any)[0].deliveryTime;
  assert.equal(time['@type'], 'ShippingDeliveryTime');
  assert.deepEqual(time.handlingTime, { '@type': 'QuantitativeValue', minValue: 3, maxValue: 7, unitCode: 'DAY' });
  assert.deepEqual(time.transitTime, { '@type': 'QuantitativeValue', minValue: 1, maxValue: 2, unitCode: 'DAY' });
  assert.equal(time.businessDays.dayOfWeek.length, 5);
  const answer = faqs(FULL_SETTINGS).find((f) => f.question === '¿Cuánto tarda en llegar mi pedido?')!.text;
  assert.match(answer, /entre 3 y 7 días laborables/);
  assert.match(answer, /24-48 horas/);
});

test('FAQ and about pages: the app footer, kept at the bottom of tall screens', () => {
  const html = faqPage(SITE, FULL_SETTINGS);
  const footer = siteFooterHtml(FULL_SETTINGS);
  assert.ok(html.includes(siteFooterHtml(FULL_SETTINGS, '/preguntas-frecuentes')));
  assert.ok(aboutPage(SITE, SETTINGS).includes(siteFooterHtml(SETTINGS, '/nosotros')));
  // The app's columns, in its order: wordmark, Contacto, Información, Síguenos.
  assert.match(
    footer,
    /^<footer class="site-footer"><svg class="footer-stitch".*<p class="footer-wordmark">Doña Galleta<\/p><p>Diseñado y hecho a mano en España\.<\/p>.*<h2>Contacto<\/h2>.*mailto:hola@example\.es.*<h2 id="footer-info-heading">Información<\/h2><nav aria-labelledby="footer-info-heading"><ul><li><a href="\/nosotros">Sobre nosotras<\/a><\/li><li><a href="\/preguntas-frecuentes">Preguntas frecuentes<\/a><\/li><li><a href="\/privacidad">Política de privacidad<\/a><\/li><li><a href="\/\?cookies" rel="nofollow">Cookies<\/a><\/li><\/ul><\/nav>.*<h2>Síguenos<\/h2>.*<\/footer>$/s,
  );
  // Síguenos: icon and name, opening the profiles.
  for (const [name, url] of [['Instagram', 'https://www\\.instagram\\.com/dona_galleta/'], ['Facebook', 'https://www\\.facebook\\.com/donagalletashop/']]) {
    assert.match(footer, new RegExp(`<a class="social" href="${url}" rel="me noopener" target="_blank"><svg class="social-icon" [^>]*aria-hidden="true"[^>]*>.*?</svg><span>${name}</span><span class="visually-hidden"> \\(se abre en una pestaña nueva\\)</span></a>`));
  }
  assert.match(html, /\.visually-hidden \{ position: absolute; width: 1px; height: 1px;[^}]*clip-path: inset\(50%\);/);
  assert.doesNotMatch(siteFooterHtml({ contact_email: null, contact_phone: null }), /mailto|tel:/);
  for (const page of [html, aboutPage(SITE, SETTINGS)]) {
    assert.equal(page.match(/<footer/g)?.length, 1);
    // The old one-line footer is gone.
    assert.doesNotMatch(page, /Contacto: /);
    assert.match(page, /body \{[^}]*display: flex; flex-direction: column; min-height: 100vh; min-height: 100dvh;/);
    assert.match(page, /flex: 1 0 auto; width: 100%;/);
    // Each link (the phone number above all) on one line.
    assert.match(page, /\.site-footer a \{ color: var\(--cream\); [^}]*white-space: nowrap; \}/);
  }
});

test('FAQ and about pages: the app backdrop and type scale', () => {
  for (const page of [faqPage(SITE, FULL_SETTINGS), aboutPage(SITE, SETTINGS)]) {
    // StoreBackdrop: sage, sage at 18%, sageLight; forest crosses at 7% every 56 px, odd rows shifted.
    assert.match(page, /linear-gradient\(var\(--sage\) 0, var\(--sage\) 18%, var\(--sage-light\) 100%\)/);
    assert.match(page, /background: var\(--forest\); opacity: \.07;/);
    assert.match(page, /mask: url\("data:image\/svg\+xml,[^"]*width='56' height='112'[^"]*"\) 0 0 \/ 56px 112px repeat/);
    assert.doesNotMatch(page, /\/ 14px 14px/); // the old dense grid
    // AppTheme: Raleway bodyLarge, Amatic SC displaySmall / headlineMedium.
    assert.match(page, /body \{[^}]*font: 16px\/24px Raleway/);
    assert.match(page, /h1 \{ font-size: 36px; line-height: 44px;/);
    assert.match(page, /h2 \{ font-size: 28px; line-height: 36px;/);
    assert.doesNotMatch(page, /clamp\(/);
    // No colour outside the palette's variables.
    const hexes = new Set(page.match(/#[0-9A-Fa-f]{6}\b/g));
    assert.deepEqual([...hexes].sort(), ['#251E1B', '#37453B', '#3E2717', '#493C36', '#A5848D', '#B9C9BE', '#DCE5DF', '#EEE4E0', '#FFFFFF']);
    assert.equal(page.match(/<h1>/g)?.length, 1);
    assert.match(page, /<svg class="title-stitch" width="140"/);
  }
});

test('FAQ and about pages: the footer marks the current page', () => {
  assert.doesNotMatch(siteFooterHtml(FULL_SETTINGS), /aria-current/);
  for (const [page, path] of [[aboutPage(SITE, SETTINGS), '/nosotros'], [faqPage(SITE, FULL_SETTINGS), '/preguntas-frecuentes']]) {
    const footer = page.slice(page.indexOf('<footer'));
    assert.equal(footer.match(/aria-current/g)?.length, 1);
    assert.match(footer, new RegExp(`<a href="${path}" aria-current="page">`));
  }
});

test('FAQ and about pages: footer layout as the app (nested Wrap) and touch-sized links', () => {
  const footer = siteFooterHtml(FULL_SETTINGS);
  // [wordmark | group of the three link columns].
  assert.match(
    footer,
    /<div class="footer-columns"><div class="footer-brand">.*?<\/div><div class="footer-links"><div class="footer-column footer-contact">.*<h2>Síguenos<\/h2>.*<\/div><\/div><\/div><\/footer>$/s,
  );
  const page = faqPage(SITE, FULL_SETTINGS);
  // Tablets: wordmark on top, the group centred; phones: stacked from the left.
  assert.match(page, /@media \(max-width: 959px\) \{\s*\.footer-columns \{ flex-direction: column; align-items: center;[^}]*\}\s*\.footer-links \{ justify-content: center;/);
  assert.match(page, /@media \(max-width: 599px\) \{\s*\.footer-columns \{ align-items: flex-start;[^}]*\}\s*\.footer-links \{ justify-content: flex-start;/);
  // 24 px links with a mouse, 44 px on touch screens.
  assert.match(page, /\.site-footer ul a \{ display: inline-flex; align-items: center; min-height: 24px; \}/);
  // 44 px on touch screens and under 600 px, as the app's _footerLinkHeight.
  assert.match(page, /@media \(pointer: coarse\), \(max-width: 599px\) \{\s*\.site-footer ul a \{ min-height: 44px; \}/);
  // Stacked, the link group still wraps within the footer (no sideways scroll on phones).
  assert.match(page, /\.footer-columns > \* \{ max-width: 100%; \}/);
  // Every footer link underlined, as the app's (no plain-text contact links).
  assert.doesNotMatch(page, /\.footer-contact a \{ text-decoration: none/);
  // The current page is marked without bold, so the columns don't move between pages.
  assert.match(page, /\.site-footer a\[aria-current="page"\] \{ text-decoration-style: dashed;/);
});

test('FAQ and about pages: one h1 and a heading outline without skipped levels', () => {
  for (const page of [faqPage(SITE, FULL_SETTINGS), aboutPage(SITE, FULL_SETTINGS)]) {
    const levels = [...page.matchAll(/<h([1-6])[\s>]/g)].map((m) => Number(m[1]));
    assert.equal(levels.filter((level) => level === 1).length, 1);
    assert.equal(levels[0], 1);
    levels.forEach((level, i) => i && assert.ok(level <= levels[i - 1] + 1, `h${levels[i - 1]} then h${level}`));
    // The footer's columns are top-level sections (h2), not nested under the last section of the page.
    assert.match(page, /<footer class="site-footer">.*<h2>Contacto<\/h2>.*<h2 id="footer-info-heading">Información<\/h2>.*<h2>Síguenos<\/h2>.*<\/footer>/s);
  }
});

test('the real page shell keeps the Google site verification tag on every page', async () => {
  const { readFileSync } = await import('node:fs');
  const shell = readFileSync('app/web/index.html', 'utf8');
  const tag = '<meta name="google-site-verification" content="77Iy-qxsHpEVf6uhJlULOMrzq1GFbRESdm-9xUJ4FTo" />';
  assert.ok(shell.includes(tag));
  const html = renderPage(shell, homePage(SITE, [], []), SITE);
  assert.equal(html.split(tag).length - 1, 1);
  assert.ok(html.indexOf(tag) < html.indexOf('</head>'));
});

test('renderPage: pages without a photo share the logo, with its size', () => {
  const html = renderPage(SHELL, { status: 200, title: 'T', description: 'D', path: '/x', body: '' }, SITE);
  assert.match(html, /<meta property="og:image" content="https:\/\/www\.example\.es\/icons\/Icon-512\.png">/);
  assert.match(html, /<meta property="og:image:width" content="512">\s*<meta property="og:image:height" content="512">/);
  assert.match(html, /<meta property="og:image:alt" content="Doña Galleta">/);
  assert.match(html, /<meta name="twitter:card" content="summary">/);
});
