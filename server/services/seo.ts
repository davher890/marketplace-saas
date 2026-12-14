import { HttpError } from '../http';
import { getProductBySlug, listCategories, listProducts } from './catalog';
import { plainText, richTextHtml } from './richText';
import { ABOUT_PATH, aboutPage } from './about';
import { FAQ_PATH, faqHtml, faqPage, faqs, type FaqSettings } from './faq';
import { PRIVACY_PATH, PRIVACY_UPDATED, privacyPage } from './privacy';
import { getSettings, internationalPhone, type ShopSettings } from './settings';
import { INFO_LINKS, SOCIAL_LINKS } from './siteLinks';

export { internationalPhone };

/**
 * HTML for search engines and link previews. The shop is a Flutter app that
 * draws on a canvas, so the plain app page has no text to index and the same
 * title on every URL. For the shop's public pages (home, categories,
 * products) the API serves the app page with, added:
 *
 * - the page's own title, description and canonical URL;
 * - Open Graph / Twitter tags (photo and price in WhatsApp, Instagram...);
 * - schema.org data for Google (product, price, breadcrumbs);
 * - the page's content as plain HTML, shown while Flutter loads and removed
 *   on its first frame;
 * - a 404 status for products and categories that don't exist.
 *
 * The Cloudflare Worker (worker/index.ts) sends `/`, `/c/:slug`,
 * `/product/:slug`, `/robots.txt`, `/sitemap.xml`, `/llms.txt`,
 * `/preguntas-frecuentes`, `/nosotros` and `/privacidad` here.
 */

export const SHOP_NAME = 'Doña Galleta';
export const TAGLINE = 'Regalos personalizados hechos a mano';
const HOME_DESCRIPTION =
  'Regalos personalizados hechos a mano: detalles con nombre para cumpleaños, comuniones, Navidad y el cole. Envíos a toda la península.';

type Category = {
  id: string;
  parent_id: string | null;
  name: string;
  slug: string;
  /** May carry formatting, like product descriptions. */
  description: string | null;
  /** The page's title in Google, instead of the name. */
  seo_title?: string | null;
  image_url: string | null;
  /** Last change to the category itself (name, description...). */
  updated_at?: string;
};

/** What the structured data needs from the shop settings. */
export type SeoSettings = FaqSettings &
  Pick<ShopSettings, 'contact_email' | 'contact_phone' | 'shipping_flat_cents' | 'free_shipping_threshold_cents'>;

/** The shop's profiles elsewhere (shared/site_links.json, also read by the app). */
export { SOCIAL_LINKS };

/** The profiles' addresses (schema.org `sameAs`): they tie the site to the brand for search engines. */
export const SOCIAL_PROFILES = SOCIAL_LINKS.map((link) => link.url);

/** `stock` null: made to order, never sold out. */
type Variant = { name: string; sku?: string | null; price_cents: number | null; is_active: boolean; position: number; stock?: number | null };

export type SeoProduct = {
  id?: string;
  name: string;
  /** The page's title in Google, instead of the name. */
  seo_title?: string | null;
  slug: string;
  /** May carry formatting (`**negrita**`, `*cursiva*`, `__subrayado__`, see `richText.ts`). */
  description: string | null;
  base_price_cents: number;
  /** Made with the customer's name or text: no returns (hasMerchantReturnPolicy). */
  is_customizable?: boolean;
  updated_at?: string;
  category_ids?: string[];
  product_variants: Variant[];
  product_images: { position: number; url: string; storage_path: string | null }[];
};

/** What goes into the app page for one URL. */
export type Page = {
  status: number;
  title: string;
  description: string;
  /** Path of the canonical URL, e.g. `/product/lapices-con-nombre`. */
  path: string;
  image?: string;
  /** Text of [image] for link previews (`og:image:alt`), e.g. the product's name. */
  imageAlt?: string;
  ogType?: 'website' | 'product';
  /** schema.org objects, one JSON-LD script each. */
  jsonLd?: object[];
  /** Visible content, already escaped. */
  body: string;
  /** Extra Open Graph `<meta property>` tags (e.g. product price). */
  meta?: Record<string, string>;
};

// --- Text helpers -------------------------------------------------------------

export function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);
}

/** JSON inside `<script>`: `<` escaped so "</script>" in a text can't close it. */
function jsonScript(data: object): string {
  return `<script type="application/ld+json">${JSON.stringify(data).replace(/</g, '\\u003c')}</script>`;
}

/** At most [max] characters, cut at a word, with "…" when cut. One line. */
export function summary(text: string | null | undefined, max = 160): string {
  const clean = (text ?? '').replace(/\s+/g, ' ').trim();
  if (clean.length <= max) return clean;
  const cut = clean.slice(0, max - 1);
  const space = cut.lastIndexOf(' ');
  return `${(space > max * 0.6 ? cut.slice(0, space) : cut).replace(/[\s,.;:]+$/, '')}…`;
}

const euros = new Intl.NumberFormat('es-ES', { style: 'currency', currency: 'EUR' });

/** 1250 -> "12,50 €". */
export function formatPrice(cents: number): string {
  return euros.format(cents / 100);
}

/** 1250 -> "12.50", for schema.org and Open Graph. */
const plainPrice = (cents: number) => (cents / 100).toFixed(2);

/** Lowest and highest price of the active variants (the base price without variants). */
export function priceRange(product: SeoProduct): { low: number; high: number; count: number } {
  const variants = product.product_variants.filter((v) => v.is_active);
  const prices = variants.length ? variants.map((v) => v.price_cents ?? product.base_price_cents) : [product.base_price_cents];
  return { low: Math.min(...prices), high: Math.max(...prices), count: prices.length };
}

/** Sold out: it has active variants and none can be bought (all with stock 0). */
export function soldOut(product: SeoProduct): boolean {
  const variants = product.product_variants.filter((v) => v.is_active);
  return variants.length > 0 && variants.every((v) => v.stock === 0);
}

const productPath = (slug: string) => `/product/${encodeURIComponent(slug)}`;
const categoryPath = (slug: string) => `/c/${encodeURIComponent(slug)}`;

/** Categories a customer can browse: active (the API only returns those) under an active parent. */
export function visibleCategories(categories: Category[]): Category[] {
  const ids = new Set(categories.map((c) => c.id));
  return categories.filter((c) => !c.parent_id || ids.has(c.parent_id));
}

/** First photo of a product (lowest position), if it has any. */
function firstImage(product: SeoProduct): string | undefined {
  return [...product.product_images].sort((a, b) => a.position - b.position)[0]?.url;
}

/**
 * The products as links, each with its first photo (named after the product,
 * so it can show up in Google Images) when [withImages].
 */
function productLinks(products: SeoProduct[], withImages = false): string {
  if (products.length === 0) return '<p>Todavía no hay productos aquí.</p>';
  const items = products.map((p) => {
    const image = withImages ? firstImage(p) : undefined;
    const photo = image
      ? `<img src="${escapeHtml(image)}" alt="${escapeHtml(p.name)}" width="160" height="160" loading="lazy" style="display:block;object-fit:cover">`
      : '';
    return `<li><a href="${productPath(p.slug)}">${photo}${escapeHtml(p.name)}</a> · desde ${formatPrice(priceRange(p).low)}</li>`;
  });
  return `<ul>${items.join('')}</ul>`;
}

function categoryLinks(categories: Category[]): string {
  if (categories.length === 0) return '';
  return `<ul>${categories.map((c) => `<li><a href="${categoryPath(c.slug)}">${escapeHtml(c.name)}</a></li>`).join('')}</ul>`;
}

function breadcrumbs(site: string, steps: { name: string; path: string }[]): object {
  return {
    '@context': 'https://schema.org',
    '@type': 'BreadcrumbList',
    itemListElement: steps.map((step, index) => ({
      '@type': 'ListItem',
      position: index + 1,
      name: step.name,
      item: `${site}${step.path}`,
    })),
  };
}

/** The shop's schema.org id, so every page's Store is the same one. */
export const storeId = (site: string) => `${site}/#store`;

// --- Pages ----------------------------------------------------------------------

export function homePage(site: string, categories: Category[], products: SeoProduct[], settings?: SeoSettings): Page {
  const visible = visibleCategories(categories);
  const top = visible.filter((c) => !c.parent_id);
  return {
    status: 200,
    title: `${SHOP_NAME} · ${TAGLINE}`,
    description: HOME_DESCRIPTION,
    path: '/',
    image: products.find((p) => p.product_images.length > 0)?.product_images[0].url,
    jsonLd: [
      {
        '@context': 'https://schema.org',
        '@type': 'Store',
        '@id': storeId(site),
        name: SHOP_NAME,
        description: TAGLINE,
        url: `${site}/`,
        logo: `${site}/icons/Icon-512.png`,
        image: `${site}/icons/Icon-512.png`,
        email: settings?.contact_email || undefined,
        telephone: internationalPhone(settings?.contact_phone),
        // Online shop shipping to all of Spain.
        areaServed: { '@type': 'Country', name: 'ES' },
        currenciesAccepted: 'EUR',
        sameAs: SOCIAL_PROFILES,
      },
      { '@context': 'https://schema.org', '@type': 'WebSite', name: SHOP_NAME, url: `${site}/` },
    ],
    body:
      `<h1>${escapeHtml(TAGLINE)}</h1>` +
      `<p>En ${SHOP_NAME} diseñamos y hacemos a mano regalos personalizados con el nombre, las iniciales o la frase que quieras: ` +
      'bolas de Navidad, tazas y termos, bolsos bordados, estuches, neceseres y detalles para invitados. ' +
      'Regalos para cumpleaños, comuniones, bodas, Navidad y para dar las gracias a las profes a final de curso.</p>' +
      '<p>Cada pieza se hace por encargo: eliges el producto, escribes el nombre o la frase y nosotros lo preparamos. ' +
      'Enviamos a toda la península, o puedes recogerlo en la tienda sin gastos de envío.</p>' +
      (settings
        ? `<h2>Preguntas frecuentes</h2>${faqHtml(faqs(settings).slice(0, 3), 'h3')}` +
          `<p><a href="${FAQ_PATH}">Ver todas las preguntas frecuentes</a></p>`
        : '') +
      (top.length ? `<h2>Categorías</h2>${categoryLinks(top)}` : '') +
      `<h2>Productos</h2>${productLinks(products)}`,
  };
}

export function categoryPage(site: string, category: Category, categories: Category[], products: SeoProduct[]): Page {
  const visible = visibleCategories(categories);
  const parent = visible.find((c) => c.id === category.parent_id);
  const children = visible.filter((c) => c.parent_id === category.id);
  const names = products.slice(0, 4).map((p) => p.name.toLowerCase());
  const text = plainText(category.description).trim();
  const description = text
    ? summary(text)
    : summary(`${category.name} en ${SHOP_NAME}, regalos personalizados hechos a mano${names.length ? `: ${names.join(', ')}` : ''}.`);
  const trail = [
    { name: SHOP_NAME, path: '/' },
    ...(parent ? [{ name: parent.name, path: categoryPath(parent.slug) }] : []),
    { name: category.name, path: categoryPath(category.slug) },
  ];
  return {
    status: 200,
    title: `${category.seo_title?.trim() || category.name} · ${SHOP_NAME}`,
    description,
    path: categoryPath(category.slug),
    image: category.image_url ?? products.map(firstImage).find(Boolean),
    jsonLd: [
      breadcrumbs(site, trail),
      {
        '@context': 'https://schema.org',
        '@type': 'ItemList',
        name: category.name,
        itemListElement: products.map((p, index) => ({
          '@type': 'ListItem',
          position: index + 1,
          url: `${site}${productPath(p.slug)}`,
          name: p.name,
        })),
      },
    ],
    body:
      (parent ? `<p><a href="${categoryPath(parent.slug)}">${escapeHtml(parent.name)}</a></p>` : '') +
      `<h1>${escapeHtml(category.seo_title?.trim() || category.name)}</h1>${richTextHtml(category.description)}` +
      categoryLinks(children) +
      productLinks(products, true),
  };
}

/**
 * Returns (FAQ "¿Puedo cambiar o devolver mi pedido?"): personalised products
 * can't be returned; the rest within 7 days, by mail, at the customer's cost.
 */
export function returnPolicy(product: Pick<SeoProduct, 'is_customizable'>): object {
  // returnPolicyCountry: where returns are sent (the workshop, in Spain).
  const base = { '@type': 'MerchantReturnPolicy', applicableCountry: 'ES', returnPolicyCountry: 'ES' };
  if (product.is_customizable === true) {
    return { ...base, returnPolicyCategory: 'https://schema.org/MerchantReturnNotPermitted' };
  }
  return {
    ...base,
    returnPolicyCategory: 'https://schema.org/MerchantReturnFiniteReturnWindow',
    merchantReturnDays: 7,
    returnFees: 'https://schema.org/ReturnFeesCustomerResponsibility',
    returnMethod: 'https://schema.org/ReturnByMail',
  };
}

/**
 * Made to order in 3-7 working days, then 24-48 h by courier (FAQ
 * "¿Cuánto tarda en llegar mi pedido?"): keep both in sync.
 */
const DELIVERY_TIME = {
  '@type': 'ShippingDeliveryTime',
  handlingTime: { '@type': 'QuantitativeValue', minValue: 3, maxValue: 7, unitCode: 'DAY' },
  transitTime: { '@type': 'QuantitativeValue', minValue: 1, maxValue: 2, unitCode: 'DAY' },
  businessDays: {
    '@type': 'OpeningHoursSpecification',
    dayOfWeek: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'].map((day) => `https://schema.org/${day}`),
  },
};

/**
 * Postal code prefixes the standard rate doesn't reach (FAQ "¿Hacéis envíos a
 * toda España?": only on request): Baleares (07), Las Palmas (35), Santa Cruz
 * de Tenerife (38), Ceuta (51) and Melilla (52).
 */
export const NO_STANDARD_SHIPPING_PREFIXES = ['07', '35', '38', '51', '52'];

/**
 * Shipping for an offer from [lowCents]: to Spain, free above the threshold,
 * otherwise the flat rate (the Madrid rate is only cheaper, so not shown);
 * and no standard shipping to the islands, Ceuta and Melilla. Google applies
 * the most specific destination, so the second entry overrides the first
 * for those postal codes.
 */
export function shippingDetails(settings: SeoSettings, lowCents: number): object[] {
  const threshold = settings.free_shipping_threshold_cents;
  const cost = threshold !== null && lowCents >= threshold ? 0 : settings.shipping_flat_cents;
  return [
    {
      '@type': 'OfferShippingDetails',
      shippingRate: { '@type': 'MonetaryAmount', value: plainPrice(cost), currency: 'EUR' },
      shippingDestination: { '@type': 'DefinedRegion', addressCountry: 'ES' },
      deliveryTime: DELIVERY_TIME,
    },
    {
      '@type': 'OfferShippingDetails',
      doesNotShip: true,
      shippingDestination: {
        '@type': 'DefinedRegion',
        addressCountry: 'ES',
        postalCodePrefix: NO_STANDARD_SHIPPING_PREFIXES,
      },
    },
  ];
}

export function productPage(site: string, product: SeoProduct, categories: Category[], settings?: SeoSettings): Page {
  const variants = product.product_variants.filter((v) => v.is_active);
  const { low, high, count } = priceRange(product);
  const images = product.product_images.map((i) => i.url);
  const url = `${site}${productPath(product.slug)}`;
  const visible = visibleCategories(categories);
  const category = (product.category_ids ?? []).map((id) => visible.find((c) => c.id === id)).find(Boolean);
  const named = variants.filter((v) => v.name && v.name !== 'Default');

  const offer = {
    priceCurrency: 'EUR',
    availability: soldOut(product) ? 'https://schema.org/OutOfStock' : 'https://schema.org/InStock',
    itemCondition: 'https://schema.org/NewCondition',
    url,
    shippingDetails: settings ? shippingDetails(settings, low) : undefined,
    hasMerchantReturnPolicy: returnPolicy(product),
  };
  const productLd = {
    '@context': 'https://schema.org',
    '@type': 'Product',
    name: product.name,
    description: summary(plainText(product.description), 5000) || undefined,
    image: images.length ? images : undefined,
    url,
    // The variant's own code when there is just one, or else the product's id,
    // which never changes (Google asks for a merchant identifier).
    sku: (variants.length === 1 && variants[0].sku?.trim()) || product.id || undefined,
    brand: { '@type': 'Brand', name: SHOP_NAME },
    offers:
      low === high
        ? { '@type': 'Offer', price: plainPrice(low), ...offer }
        : { '@type': 'AggregateOffer', lowPrice: plainPrice(low), highPrice: plainPrice(high), offerCount: count, ...offer },
  };

  return {
    status: 200,
    title: `${product.seo_title?.trim() || product.name} · ${SHOP_NAME}`,
    description: summary(plainText(product.description)) || `${product.name}, hecho a mano en ${SHOP_NAME}.`,
    path: productPath(product.slug),
    image: images[0],
    imageAlt: images.length ? product.name : undefined,
    ogType: 'product',
    meta: { 'product:price:amount': plainPrice(low), 'product:price:currency': 'EUR' },
    jsonLd: [
      productLd,
      breadcrumbs(site, [
        { name: SHOP_NAME, path: '/' },
        ...(category ? [{ name: category.name, path: categoryPath(category.slug) }] : []),
        { name: product.name, path: productPath(product.slug) },
      ]),
    ],
    body:
      (category ? `<p><a href="${categoryPath(category.slug)}">${escapeHtml(category.name)}</a></p>` : '') +
      `<h1>${escapeHtml(product.name)}</h1>` +
      `<p><strong>${low === high ? '' : 'Desde '}${formatPrice(low)}</strong></p>` +
      (images[0] ? `<img src="${escapeHtml(images[0])}" alt="${escapeHtml(product.name)}" width="320">` : '') +
      richTextHtml(product.description) +
      (named.length
        ? `<h2>Opciones</h2><ul>${named
            .map((v) => `<li>${escapeHtml(v.name)} · ${formatPrice(v.price_cents ?? product.base_price_cents)}</li>`)
            .join('')}</ul>`
        : ''),
  };
}

export function notFoundPage(path: string): Page {
  return {
    status: 404,
    title: `Página no encontrada · ${SHOP_NAME}`,
    description: HOME_DESCRIPTION,
    path,
    body: `<h1>Página no encontrada</h1><p><a href="/">Volver a la tienda</a></p>`,
  };
}

// --- Into the app page ------------------------------------------------------

const BOX_STYLE =
  'max-width:720px;margin:0 auto;padding:24px 16px;font-family:Raleway,system-ui,sans-serif;color:#37453B;line-height:1.5';

/**
 * The app page ([shell], the built `index.html`) with [page]'s title, tags
 * and content. The content sits before Flutter's script and is removed when
 * Flutter shows its first frame.
 */
/** How to reach the shop, under every page's content (the app draws its own footer). */
export function contactHtml(settings: Pick<ShopSettings, 'contact_email' | 'contact_phone'>): string {
  const items = [
    settings.contact_email &&
      `<a href="mailto:${escapeHtml(settings.contact_email)}">${escapeHtml(settings.contact_email)}</a>`,
    settings.contact_phone &&
      `<a href="tel:${escapeHtml(settings.contact_phone.replace(/\s/g, ''))}">${escapeHtml(settings.contact_phone)}</a>`,
    // rel="me": the shop's own profiles, as in siteFooterHtml and the `sameAs` data.
    ...SOCIAL_LINKS.map((link) => `<a href="${escapeHtml(link.url)}" rel="me">${escapeHtml(link.name)}</a>`),
  ].filter(Boolean);
  return (
    `<footer><p><strong>${SHOP_NAME}</strong> · Diseñado y hecho a mano en España.</p>` +
    `<p>Contacto: ${items.join(' · ')}</p>` +
    // The pages of the footer's Información (the app's own footer has the cookies button).
    `<p>${INFO_LINKS.filter((link) => !link.action)
      .map((link) => `<a href="${escapeHtml(link.path)}">${escapeHtml(link.label)}</a>`)
      .join(' · ')}</p></footer>`
  );
}

// --- Standalone pages (/nosotros, /preguntas-frecuentes, /privacidad) ----------
// They don't load Flutter, so they reproduce the app's look in CSS: the same
// palette (AppColors), backdrop (StoreBackdrop), type scale (AppTheme) and
// footer (SiteFooter in app/lib/widgets/site_footer.dart).

/**
 * The app's StitchDivider (app/lib/widgets/decor.dart) as an inline SVG: a
 * running stitch with a heart in the middle, in `currentColor`.
 */
export function stitchSvg(width: number, className: string): string {
  const mid = width / 2;
  const y = 8;
  const dash = 7, gap = 5, heartRoom = 14, r = 3.2;
  const lines: string[] = [];
  for (let x = 0; x + dash < mid - heartRoom; x += dash + gap) lines.push(`M${x} ${y}h${dash}M${width - x} ${y}h-${dash}`);
  const n = (v: number) => Number(v.toFixed(2));
  return (
    `<svg class="${className}" width="${width}" height="16" viewBox="0 0 ${width} 16" aria-hidden="true" focusable="false">` +
    `<path d="${lines.join('')}" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>` +
    `<circle cx="${n(mid - r)}" cy="${y - 1.5}" r="${r}" fill="currentColor"/>` +
    `<circle cx="${n(mid + r)}" cy="${y - 1.5}" r="${r}" fill="currentColor"/>` +
    `<path d="M${n(mid - 2 * r)} ${y - 0.5}H${n(mid + 2 * r)}L${mid} ${n(y + 2 * r + 0.5)}Z" fill="currentColor"/>` +
    `</svg>`
  );
}

/** Outline glyphs of the profiles, the same geometry as SocialIcon in app/lib/widgets/social_icons.dart. */
const SOCIAL_ICONS: Record<string, string> = {
  Instagram: '<rect x="3" y="3" width="18" height="18" rx="5.5"/><circle cx="12" cy="12" r="4"/><circle cx="17" cy="7" r="1.1" fill="currentColor" stroke="none"/>',
  Facebook: '<circle cx="12" cy="12" r="9.2"/><path d="M15.5 7.5H14a2.5 2.5 0 0 0-2.5 2.5v11M9 13.2h6"/>',
};

function socialIcon(name: string): string {
  return (
    '<svg class="social-icon" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    `stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${SOCIAL_ICONS[name] ?? ''}</svg>`
  );
}

/**
 * The shop's footer on the standalone pages, as the app's: the wordmark, then
 * Contacto, Información and Síguenos (grouped, as the app's nested Wrap).
 * [currentPath] marks the Información link of the page being shown with
 * `aria-current="page"`. Styled by [SITE_CSS].
 */
export function siteFooterHtml(
  settings: Pick<ShopSettings, 'contact_email' | 'contact_phone'>,
  currentPath?: string,
): string {
  const contact = [
    settings.contact_email &&
      `<li><a href="mailto:${escapeHtml(settings.contact_email)}">${escapeHtml(settings.contact_email)}</a></li>`,
    settings.contact_phone &&
      `<li><a href="tel:${escapeHtml(settings.contact_phone.replace(/\s/g, ''))}">${escapeHtml(settings.contact_phone)}</a></li>`,
  ].filter(Boolean);
  // The same links as the app's footer (shared/site_links.json). Cookies goes
  // to the shop, which reopens its cookie banner for `/?cookies`: an action,
  // not a page, so nofollow keeps crawlers off that copy of the home page
  // (its canonical is `/` anyway).
  const info = INFO_LINKS.map(
    (link) =>
      `<li><a href="${escapeHtml(link.path)}"${link.action ? ' rel="nofollow"' : ''}` +
      `${link.path === currentPath ? ' aria-current="page"' : ''}>` +
      `${escapeHtml(link.label)}</a></li>`,
  );
  // They open in a new tab: say so to screen readers too.
  const social = SOCIAL_LINKS.map(
    (link) =>
      `<li><a class="social" href="${escapeHtml(link.url)}" rel="me noopener" target="_blank">` +
      `${socialIcon(link.name)}<span>${escapeHtml(link.name)}</span>` +
      `<span class="visually-hidden"> (se abre en una pestaña nueva)</span></a></li>`,
  );
  const column = (heading: string, items: string[], className = 'footer-column') =>
    `<div class="${className}"><h2>${heading}</h2><ul>${items.join('')}</ul></div>`;
  return (
    `<footer class="site-footer">${stitchSvg(240, 'footer-stitch')}<div class="footer-columns">` +
    `<div class="footer-brand"><p class="footer-wordmark">${SHOP_NAME}</p><p>Diseñado y hecho a mano en España.</p></div>` +
    `<div class="footer-links">` +
    column('Contacto', contact as string[], 'footer-column footer-contact') +
    // The site's pages: a navigation landmark named by its heading.
    `<div class="footer-column"><h2 id="footer-info-heading">Información</h2>` +
    `<nav aria-labelledby="footer-info-heading"><ul>${info.join('')}</ul></nav></div>` +
    column('Síguenos', social) +
    `</div></div></footer>`
  );
}

/** The faint cross-stitch of the app's backdrop: crosses every 56 px, odd rows shifted half a step. */
const CROSSES =
  "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='56' height='112'%3E%3Cpath d='M25 25l6 6m0-6l-6 6M-3 81l6 6m0-6l-6 6M53 81l6 6m0-6l-6 6' stroke='%23000' stroke-width='1.2' stroke-linecap='round'/%3E%3C/svg%3E\")";

/**
 * What the standalone pages share with the app: palette (AppColors), page
 * backdrop (StoreBackdrop), type scale (AppTheme: Material 3 sizes, Raleway
 * body, Amatic SC headings) and the footer ([siteFooterHtml]).
 */
export const SITE_CSS = `
    :root { --sage: #B9C9BE; --sage-light: #DCE5DF; --forest: #37453B; --cream: #EEE4E0;
            --cocoa: #493C36; --chocolate: #3E2717; --ink: #251E1B; --mauve: #A5848D; --surface: #FFFFFF;
            --hand: "Amatic SC", cursive; }
    * { box-sizing: border-box; }
    html { background: var(--sage); }
    /* A column as tall as the screen: the footer stays at the bottom. Body
       text is the app's bodyLarge: Raleway 16/24, ink. */
    body { margin: 0; color: var(--ink); font: 16px/24px Raleway, Georgia, serif; letter-spacing: .5px;
           display: flex; flex-direction: column; min-height: 100vh; min-height: 100dvh; }
    /* The app's backdrop, fixed behind the content like the app's (it doesn't
       scroll): sage fading into sageLight, under sparse forest crosses at 7%.
       The crosses are a mask over a palette colour, so no hex in the SVG. */
    body::before, body::after { content: ""; position: fixed; inset: 0; z-index: -1; pointer-events: none; }
    body::before { background: linear-gradient(var(--sage) 0, var(--sage) 18%, var(--sage-light) 100%); }
    body::after { background: var(--forest); opacity: .07;
                  -webkit-mask: ${CROSSES} 0 0 / 56px 112px repeat; mask: ${CROSSES} 0 0 / 56px 112px repeat; }
    a { color: var(--forest); }
    a:focus-visible { outline: 3px solid var(--forest); outline-offset: 3px; border-radius: 6px; }
    /* Read by screen readers, not shown. */
    .visually-hidden { position: absolute; width: 1px; height: 1px; margin: -1px; padding: 0; overflow: hidden;
                       clip: rect(0 0 0 0); clip-path: inset(50%); white-space: nowrap; border: 0; }
    p { margin: 0 0 8px; }
    /* Headings as the app's text theme: Amatic SC 700, chocolate, 1.2 px tracking.
       h1 = displaySmall (36/44), h2 = headlineMedium (28/36), h3 = headlineSmall (24/32). */
    h1, h2, h3 { font-family: var(--hand); font-weight: 700; letter-spacing: 1.2px; color: var(--chocolate); }
    h1 { font-size: 36px; line-height: 44px; margin: 0; }
    h2 { font-size: 28px; line-height: 36px; margin: 0 0 8px; }
    h3 { font-size: 24px; line-height: 32px; margin: 0 0 4px; }
    /* The page title's stitch, as SectionTitle's (StitchDivider 140, mauve). */
    .title-stitch { display: block; margin: 4px auto 0; color: var(--mauve); }
    .site-header { text-align: center; padding: 20px 16px 8px; }
    /* The wordmark: AppTheme.wordmark (Sacramento, 48). */
    .wordmark { font: 48px/1.2 Sacramento, cursive; letter-spacing: 0; color: var(--chocolate); text-decoration: none; }
    /* The app's FilledButton: forest, cream labelLarge (14/20, 600). */
    .back { text-align: center; margin-top: 28px; }
    .back a { display: inline-block; background: var(--forest); color: var(--cream); text-decoration: none;
              padding: 16px 24px; border-radius: 999px; font-size: 14px; line-height: 20px; font-weight: 600;
              letter-spacing: .1px; box-shadow: 0 6px 14px rgb(62 39 23 / 14%); }
    .back a:hover { background: var(--chocolate); }

    /* Footer: the app's SiteFooter. Cocoa, a cream stitch along the top, then
       columns 64 px apart that wrap (Flutter's Wrap), top-aligned so the
       headings share a line. Text is bodyMedium (14/20) in cream; headings
       headlineMedium in cream. */
    .site-footer { margin-top: 64px; background: var(--cocoa); color: var(--cream); padding: 12px 24px 32px;
                   font-size: 14px; line-height: 20px; letter-spacing: .25px; }
    .footer-stitch { display: block; margin: 0 auto 20px; color: var(--cream); }
    /* The app's nested Wrap: [wordmark | the three link columns as a group]. */
    .footer-columns { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: flex-start;
                      gap: 24px 64px; max-width: 1100px; margin: 0 auto; }
    .footer-links { display: flex; flex-wrap: wrap; align-items: flex-start; gap: 24px 64px; }
    /* Never wider than the footer: stacked, the link group still wraps its
       columns (as the app's Wrap) instead of running off a phone's screen. */
    .footer-columns > * { max-width: 100%; }
    /* When they don't fit in a row (tablets), the wordmark goes on top and the
       three link columns stay together, centred below it: no column left
       alone on a second row. */
    @media (max-width: 959px) {
      .footer-columns { flex-direction: column; align-items: center; text-align: center; }
      .footer-links { justify-content: center; text-align: left; }
    }
    /* Phones: everything stacked, from the left edge. */
    @media (max-width: 599px) {
      .footer-columns { align-items: flex-start; text-align: left; }
      .footer-links { justify-content: flex-start; }
    }
    .site-footer p { margin: 0; }
    /* AppTheme.wordmark(size: 40): weight 600 (Sacramento has only 400, so
       both Flutter and the browser embolden it) and the font's own line
       height, as Flutter's Text. */
    .site-footer .footer-wordmark { font: 600 40px/normal Sacramento, cursive; letter-spacing: 0; margin-bottom: 4px; }
    .site-footer h2 { color: var(--cream); margin: 0 0 8px; }
    /* Links 24 px tall back to back: the app's 20 px lines 4 px apart, but
       the whole step is clickable (WCAG 2.5.8 target size). */
    .site-footer ul { list-style: none; margin: 0; padding: 0; display: grid; }
    /* Flex items, not inline boxes: no line box around the links, so a row
       with an icon is exactly as tall as one without. */
    .site-footer li { display: flex; }
    .site-footer ul a { display: inline-flex; align-items: center; min-height: 24px; }
    /* On touch screens and phones (under 600 px, as the app), 44 px tall
       (Apple's / WCAG 2.5.5 size), still back to back. */
    @media (pointer: coarse), (max-width: 599px) {
      .site-footer ul a { min-height: 44px; }
    }
    /* Keep each link (the phone number above all) on one line. */
    .site-footer a { color: var(--cream); text-decoration-color: var(--cream); white-space: nowrap; }
    .site-footer a:focus-visible { outline-color: var(--cream); }
    /* The page being shown: a thicker, dashed underline, like the footer's
       running stitch, so the visitor sees where they are. Same width as the
       other links (no bold), so the columns sit as on every other page. */
    .site-footer a[aria-current="page"] { text-decoration-style: dashed; text-decoration-thickness: 2px;
                                          text-underline-offset: 4px; }
    .site-footer .social { display: inline-flex; align-items: center; gap: 8px; }
    .social-icon { flex: none; }
    @media (prefers-reduced-motion: no-preference) {
      .site-footer .social .social-icon { transition: transform 200ms ease; }
      .site-footer .social:hover .social-icon, .site-footer .social:focus-visible .social-icon { transform: rotate(-8deg) scale(1.1); }
    }
`;

export function renderPage(
  shell: string,
  page: Page,
  site: string,
  contact?: Pick<ShopSettings, 'contact_email' | 'contact_phone'>,
): string {
  const url = `${site}${page.path}`;
  const image = page.image ? (/^https?:/.test(page.image) ? page.image : `${site}${page.image}`) : `${site}/icons/Icon-512.png`;
  const og: Record<string, string> = {
    'og:site_name': SHOP_NAME,
    'og:locale': 'es_ES',
    'og:type': page.ogType ?? 'website',
    'og:title': page.title,
    'og:description': page.description,
    'og:url': url,
    'og:image': image,
    // The logo's size is known; product photos vary, so previews measure them.
    ...(page.image ? {} : { 'og:image:width': '512', 'og:image:height': '512' }),
    'og:image:alt': page.image ? (page.imageAlt ?? page.title) : SHOP_NAME,
    ...page.meta,
  };
  const head = [
    `<link rel="canonical" href="${escapeHtml(url)}">`,
    ...Object.entries(og).map(([key, value]) => `<meta property="${key}" content="${escapeHtml(value)}">`),
    `<meta name="twitter:card" content="${page.image ? 'summary_large_image' : 'summary'}">`,
    ...(page.status === 404 ? ['<meta name="robots" content="noindex">'] : []),
    ...(page.jsonLd ?? []).map(jsonScript),
  ].join('\n  ');

  const title = `<title>${escapeHtml(page.title)}</title>`;
  const description = `<meta name="description" content="${escapeHtml(page.description)}">`;
  let html = /<title>[\s\S]*?<\/title>/.test(shell)
    ? shell.replace(/<title>[\s\S]*?<\/title>/, () => title)
    : shell.replace('</head>', () => `  ${title}\n</head>`);
  html = /<meta name="description"[^>]*>/.test(html)
    ? html.replace(/<meta name="description"[^>]*>/, () => description)
    : html.replace('</head>', () => `  ${description}\n</head>`);
  html = html.replace('</head>', () => `  ${head}\n</head>`);

  const content =
    `<div id="dg-seo" style="${BOX_STYLE}">${page.body}${contact ? contactHtml(contact) : ''}</div>\n` +
    `  <script>window.addEventListener('flutter-first-frame',function(){var e=document.getElementById('dg-seo');if(e)e.remove();});</script>`;
  return html.replace(/<body([^>]*)>/, (match) => `${match}\n  ${content}`);
}

// --- robots.txt and sitemap -------------------------------------------------

/** Only production is indexed; previews ask crawlers to stay away. */
export function robotsTxt(site: string, production: boolean): string {
  if (!production) return 'User-agent: *\nDisallow: /\n';
  return [
    'User-agent: *',
    'Allow: /',
    // Signed-in, admin and one-off pages: nothing to index.
    ...['/admin', '/api/', '/cart', '/checkout', '/login', '/reset-password', '/profile', '/orders', '/buscar'].map(
      (path) => `Disallow: ${path}`,
    ),
    '',
    `Sitemap: ${site}/sitemap.xml`,
    '',
  ].join('\n');
}

/** The most recent of some ISO dates (they sort as text), if any. */
function latest(dates: (string | null | undefined)[]): string | undefined {
  return dates.reduce<string | undefined>((max, date) => (date && (!max || date > max) ? date : max), undefined);
}

export function sitemapXml(site: string, categories: Category[], products: SeoProduct[]): string {
  const entry = (path: string, lastmod?: string) =>
    `  <url><loc>${escapeHtml(`${site}${path}`)}</loc>${lastmod ? `<lastmod>${lastmod.slice(0, 10)}</lastmod>` : ''}</url>`;
  const visible = visibleCategories(categories);
  // A category's page changes with the category itself and with any product
  // it shows: its own and its sub-categories' (a main category lists both).
  const categoryLastmod = (category: Category) => {
    const ids = new Set([category.id, ...visible.filter((c) => c.parent_id === category.id).map((c) => c.id)]);
    return latest([
      category.updated_at,
      ...products.filter((p) => (p.category_ids ?? []).some((id) => ids.has(id))).map((p) => p.updated_at),
    ]);
  };
  return [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    entry('/', latest([...products.map((p) => p.updated_at), ...visible.map((c) => c.updated_at)])),
    ...visible.map((c) => entry(categoryPath(c.slug), categoryLastmod(c))),
    ...products.map((p) => entry(productPath(p.slug), p.updated_at)),
    entry(ABOUT_PATH),
    entry(FAQ_PATH),
    entry(PRIVACY_PATH, PRIVACY_UPDATED),
    '</urlset>',
    '',
  ].join('\n');
}

// --- Serving ----------------------------------------------------------------

/** The site's public address: SITE_URL, or the address the request came to. */
export function siteUrl(request: Request): string {
  const configured = process.env.SITE_URL?.trim().replace(/\/+$/, '');
  return configured || new URL(request.url).origin;
}

let cachedShell: string | undefined;

/**
 * Where the app page comes from when not from the site itself: the Cloudflare
 * Worker reads it from its static files (worker/index.ts), as a Worker can't
 * reliably fetch its own address.
 */
let shellSource: (() => Promise<Response>) | undefined;

export function setAppShellSource(source: () => Promise<Response>): void {
  shellSource = source;
}

/**
 * The built app page. `scripts/build-web.sh` publishes it as `app.html`
 * (not `index.html`, so `/` reaches the Worker instead of a static file).
 * Read once per instance: an instance belongs to one deployment. Without a
 * source (the local API server), it is fetched from the request's origin; a
 * redirect or any other page must never be taken for the app page.
 */
async function appShell(request: Request): Promise<string> {
  if (cachedShell) return cachedShell;
  const response = shellSource
    ? await shellSource()
    : await fetch(new URL('/app.html', new URL(request.url).origin), {
        redirect: 'manual',
        signal: AbortSignal.timeout(5000),
      });
  if (response.status !== 200) throw new Error(`app.html: ${response.status}`);
  const text = await response.text();
  if (!text.includes('flutter_bootstrap.js')) throw new Error('app.html is not the app page');
  cachedShell = text;
  return cachedShell;
}

const PUBLIC_CACHE = 'public, max-age=0, s-maxage=300, stale-while-revalidate=86400';

function html(body: string, status: number, cache: string): Response {
  return new Response(body, {
    status,
    headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': cache },
  });
}

/**
 * The app page for a shop URL, with [load]'s page in it. A missing product or
 * category gives a 404 page; if the catalog can't be read, the plain app page
 * (customers still get the shop).
 */
export async function pageResponse(request: Request, path: string, load: (site: string) => Promise<Page>): Promise<Response> {
  let shell: string;
  try {
    shell = await appShell(request);
  } catch (error) {
    console.error('SEO: could not read the app page', error);
    return new Response('Service unavailable', { status: 503, headers: { 'Retry-After': '5', 'Cache-Control': 'no-store' } });
  }
  const site = siteUrl(request);
  // Contact details for the footer; the page still works without them.
  const contact = getSettings().catch((error) => {
    console.error('SEO: could not read the shop settings', error);
    return undefined;
  });
  try {
    const page = await load(site);
    return html(renderPage(shell, page, site, await contact), page.status, PUBLIC_CACHE);
  } catch (error) {
    if (error instanceof HttpError && error.status === 404) {
      return html(renderPage(shell, notFoundPage(path), site, await contact), 404, 'public, max-age=0, s-maxage=60');
    }
    console.error('SEO: could not build', path, error);
    return html(shell, 200, 'no-store');
  }
}

export const loadHome = async (site: string) => {
  const [categories, products, settings] = await Promise.all([
    listCategories(),
    listProducts({ sort: 'name' }),
    getSettings(),
  ]);
  return homePage(site, categories as Category[], products as unknown as SeoProduct[], settings);
};

export const loadCategory = (slug: string) => async (site: string) => {
  const [categories, products] = await Promise.all([listCategories(), listProducts({ category: slug, sort: 'price' })]);
  const category = (categories as Category[]).find((c) => c.slug === slug.toLowerCase());
  if (!category || !visibleCategories(categories as Category[]).includes(category)) {
    throw new HttpError(404, 'Category not found');
  }
  return categoryPage(site, category, categories as Category[], products as unknown as SeoProduct[]);
};

export const loadProduct = (slug: string) => async (site: string) => {
  const [product, categories, settings] = await Promise.all([getProductBySlug(slug), listCategories(), getSettings()]);
  return productPage(site, product as unknown as SeoProduct, categories as Category[], settings);
};

/** Any other address the shop doesn't have: the 404 page. */
export const loadNotFound = async (): Promise<Page> => {
  throw new HttpError(404, 'Page not found');
};

/**
 * Whether search engines may index this deployment: only requests to the
 * SITE_URL host. Previews and the *.workers.dev address are not indexed.
 */
export function indexable(request: Request): boolean {
  const configured = process.env.SITE_URL?.trim();
  if (!configured) return false;
  try {
    return new URL(configured).host === new URL(request.url).host;
  } catch {
    return false;
  }
}

export async function robotsResponse(request: Request): Promise<Response> {
  return new Response(robotsTxt(siteUrl(request), indexable(request)), {
    headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': PUBLIC_CACHE },
  });
}

export async function sitemapResponse(request: Request): Promise<Response> {
  const [categories, products] = await Promise.all([listCategories(), listProducts({ sort: 'name' })]);
  return new Response(sitemapXml(siteUrl(request), categories as Category[], products as unknown as SeoProduct[]), {
    headers: { 'Content-Type': 'application/xml; charset=utf-8', 'Cache-Control': PUBLIC_CACHE },
  });
}

/**
 * /llms.txt (llmstxt.org): what the shop is and where things are, in Markdown,
 * for AI assistants that read it.
 */
export function llmsTxt(site: string, categories: Category[], settings?: SeoSettings): string {
  const top = visibleCategories(categories).filter((c) => !c.parent_id);
  const contact = [settings?.contact_email, settings?.contact_phone].filter(Boolean).join(' · ');
  return [
    `# ${SHOP_NAME}`,
    '',
    `> ${HOME_DESCRIPTION}`,
    '',
    `${SHOP_NAME} diseña y hace a mano regalos personalizados con nombre, iniciales o frases, por encargo, desde España.`,
    'Los pedidos se hacen en la tienda online; el pago y los detalles de la personalización se confirman después con la tienda.',
    ...(contact ? ['', `Contacto: ${contact}`] : []),
    '',
    '## Categorías',
    '',
    ...top.map((c) => `- [${c.name}](${site}${categoryPath(c.slug)})${c.seo_title?.trim() ? `: ${c.seo_title.trim()}` : ''}`),
    '',
    '## Información',
    '',
    `- [Sobre nosotras](${site}${ABOUT_PATH}): quiénes somos, cómo hacemos cada pieza a mano y el equipo`,
    `- [Preguntas frecuentes](${site}${FAQ_PATH}): envíos, plazos de entrega, gastos de envío, personalización, pago, recogida, pedidos para clases y eventos, cambios y devoluciones`,
    `- [Política de privacidad](${site}${PRIVACY_PATH})`,
    `- [Mapa del sitio](${site}/sitemap.xml): todas las páginas de productos`,
    ...SOCIAL_LINKS.map((link) => `- [${link.name}](${link.url})`),
    '',
  ].join('\n');
}

export async function llmsResponse(request: Request): Promise<Response> {
  const [categories, settings] = await Promise.all([listCategories(), getSettings()]);
  return new Response(llmsTxt(siteUrl(request), categories as Category[], settings), {
    headers: { 'Content-Type': 'text/markdown; charset=utf-8', 'Cache-Control': PUBLIC_CACHE },
  });
}

export async function faqResponse(request: Request): Promise<Response> {
  return html(faqPage(siteUrl(request), await getSettings()), 200, PUBLIC_CACHE);
}

export async function aboutResponse(request: Request): Promise<Response> {
  return html(aboutPage(siteUrl(request), await getSettings()), 200, PUBLIC_CACHE);
}

export async function privacyResponse(request: Request): Promise<Response> {
  return html(privacyPage(siteUrl(request), await getSettings()), 200, PUBLIC_CACHE);
}
