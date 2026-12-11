import assert from 'node:assert/strict';
import { test } from 'node:test';

import { type FeedCategory, type FeedProduct, FEED_COLUMNS, feedRow, feedWarnings, merchantFeed } from './merchantFeed';
import type { ShopSettings } from './settings';

const site = 'https://shop.example.es';
const settings: ShopSettings = {
  shipping_flat_cents: 600,
  shipping_madrid_cents: 500,
  free_shipping_threshold_cents: 6000,
  contact_email: null,
  contact_phone: null,
};
const categories: FeedCategory[] = [
  { id: 'nav', parent_id: null, name: 'Navidad' },
  { id: 'bolas', parent_id: 'nav', name: 'Packs bolas' },
];

function product(overrides: Partial<FeedProduct> = {}): FeedProduct {
  return {
    id: 'p1',
    name: 'Bola de color',
    seo_title: null,
    slug: 'bola-color',
    description: '**Bola** de color\tcon nombre.\n\nHecha a mano.',
    base_price_cents: 700,
    category_ids: ['bolas'],
    product_variants: [],
    product_images: [
      { position: 1, url: 'https://img/2.jpg', storage_path: null },
      { position: 0, url: 'https://img/1.jpg', storage_path: null },
    ],
    ...overrides,
  };
}

test('feed row: Merchant Center fields for one product', () => {
  const row = feedRow(site, product(), categories, settings);
  assert.deepEqual(row, {
    id: 'p1',
    title: 'Bola de color',
    description: 'Bola de color con nombre. Hecha a mano.',
    link: 'https://shop.example.es/product/bola-color',
    image_link: 'https://img/1.jpg',
    additional_image_link: 'https://img/2.jpg',
    availability: 'in_stock',
    price: '7.00 EUR',
    condition: 'new',
    brand: 'Doña Galleta',
    identifier_exists: 'no',
    product_type: 'Navidad > Packs bolas',
    shipping: 'ES:::6.00 EUR',
  });
});

test('feed row: Google title, lowest variant price, free shipping, sold out', () => {
  const row = feedRow(
    site,
    product({
      seo_title: 'Bola de Navidad personalizada',
      product_variants: [
        { name: 'Grande', price_cents: 9000, is_active: true, position: 1, stock: 0 },
        { name: 'Pequeña', price_cents: 6500, is_active: true, position: 0, stock: 0 },
        { name: 'Vieja', price_cents: 100, is_active: false, position: 2, stock: 5 },
      ],
    }),
    categories,
    settings,
  );
  assert.equal(row.title, 'Bola de Navidad personalizada');
  assert.equal(row.price, '65.00 EUR');
  assert.equal(row.shipping, 'ES:::0.00 EUR');
  assert.equal(row.availability, 'out_of_stock');
});

test('feed row: long titles cut to 150 characters, at most 10 extra images, no description falls back to the title', () => {
  const images = Array.from({ length: 13 }, (_, i) => ({ position: i, url: `https://img/${i}.jpg`, storage_path: null }));
  const row = feedRow(site, product({ name: 'x'.repeat(200), description: null, product_images: images }), categories, settings);
  assert.equal(row.title.length, 150);
  assert.equal(row.description, row.title);
  assert.equal(row.additional_image_link.split(',').length, 10);
});

test('merchant feed: tab-separated, a header and one line per product, no stray tabs or newlines', () => {
  const file = merchantFeed(site, [product(), product({ id: 'p2', name: 'Otra\tcon\ntab' })], categories, settings);
  const lines = file.trimEnd().split('\n');
  assert.equal(lines.length, 3);
  assert.equal(lines[0], FEED_COLUMNS.join('\t'));
  for (const line of lines) assert.equal(line.split('\t').length, FEED_COLUMNS.length);
  assert.ok(file.endsWith('\n'));
});

test('feed warnings: no photo, different prices, no category', () => {
  const warnings = feedWarnings([
    product(),
    product({
      name: 'Bolso',
      product_images: [],
      category_ids: [],
      product_variants: [
        { name: 'A', price_cents: 4400, is_active: true, position: 0 },
        { name: 'B', price_cents: 5300, is_active: true, position: 1 },
      ],
    }),
  ]);
  assert.equal(warnings.length, 3);
  assert.ok(warnings.every((w) => w.endsWith(': Bolso')));
});
