import { plainText } from './richText';
import { type SeoProduct, priceRange, SHOP_NAME, soldOut, summary } from './seo';
import type { ShopSettings } from './settings';

// Product file for Google Merchant Center ("Add products from a file"), as
// tab-separated text: https://support.google.com/merchants/answer/7052112
// One item per product, at its lowest price (the "desde" price the shop
// shows). Built by `npm run merchant-feed` (scripts/merchant-feed.ts).

export type FeedCategory = { id: string; parent_id: string | null; name: string };

export type FeedProduct = SeoProduct & { id: string };

export const FEED_COLUMNS = [
  'id',
  'title',
  'description',
  'link',
  'image_link',
  'additional_image_link',
  'availability',
  'price',
  'condition',
  'brand',
  'identifier_exists',
  'product_type',
  'shipping',
] as const;

/** Google allows 150 characters in a title and 10 extra images. */
const MAX_TITLE = 150;
const MAX_DESCRIPTION = 5000;
const MAX_EXTRA_IMAGES = 10;

/** One line, no tabs: a tab or newline would break the file's columns. */
const cell = (text: string) => text.replace(/\s+/g, ' ').trim();

/** 1250 -> "12.50 EUR". */
const money = (cents: number) => `${(cents / 100).toFixed(2)} EUR`;

/** "Navidad > Packs bolas": the category with its parents, as product_type. */
function categoryPath(id: string, categories: Map<string, FeedCategory>, seen = new Set<string>()): string {
  const category = categories.get(id);
  if (!category || seen.has(id)) return '';
  seen.add(id);
  const parent = category.parent_id ? categoryPath(category.parent_id, categories, seen) : '';
  return parent ? `${parent} > ${category.name}` : category.name;
}

/** Standard shipping to Spain for an order of [price]: free from the threshold. */
function shipping(settings: ShopSettings, price: number): string {
  const free = settings.free_shipping_threshold_cents;
  const cost = free != null && price >= free ? 0 : settings.shipping_flat_cents;
  return `ES:::${money(cost)}`;
}

export type FeedRow = Record<(typeof FEED_COLUMNS)[number], string>;

/** The feed's row for one product. */
export function feedRow(site: string, product: FeedProduct, categories: FeedCategory[], settings: ShopSettings): FeedRow {
  const { low } = priceRange(product);
  const images = [...product.product_images].sort((a, b) => a.position - b.position).map((i) => i.url).filter(Boolean);
  const byId = new Map(categories.map((c) => [c.id, c]));
  const type = (product.category_ids ?? []).map((id) => categoryPath(id, byId)).find(Boolean) ?? '';
  const title = cell(product.seo_title?.trim() || product.name).slice(0, MAX_TITLE);
  return {
    id: product.id,
    title,
    description: cell(summary(plainText(product.description), MAX_DESCRIPTION)) || title,
    link: `${site}/product/${encodeURIComponent(product.slug)}`,
    image_link: images[0] ?? '',
    additional_image_link: images.slice(1, 1 + MAX_EXTRA_IMAGES).join(','),
    availability: soldOut(product) ? 'out_of_stock' : 'in_stock',
    price: money(low),
    condition: 'new',
    brand: SHOP_NAME,
    // Handmade: no barcode (GTIN) or manufacturer part number.
    identifier_exists: 'no',
    product_type: cell(type),
    shipping: shipping(settings, low),
  };
}

/** The whole file: a header line and one line per product. */
export function merchantFeed(site: string, products: FeedProduct[], categories: FeedCategory[], settings: ShopSettings): string {
  const rows = products.map((p) => feedRow(site, p, categories, settings));
  const lines = [FEED_COLUMNS.join('\t'), ...rows.map((row) => FEED_COLUMNS.map((c) => cell(row[c])).join('\t'))];
  return `${lines.join('\n')}\n`;
}

/** Things Merchant Center may reject or flag, in Spanish for the shop owner. */
export function feedWarnings(products: FeedProduct[]): string[] {
  const warnings: string[] = [];
  for (const product of products) {
    const { low, high } = priceRange(product);
    if (!product.product_images.some((i) => i.url)) warnings.push(`Sin foto (Google lo rechaza): ${product.name}`);
    if (low !== high) {
      warnings.push(`Opciones con precio distinto (${money(low)} – ${money(high)}), va con el más bajo: ${product.name}`);
    }
    if (!(product.category_ids ?? []).length) warnings.push(`Sin categoría: ${product.name}`);
  }
  return warnings;
}
