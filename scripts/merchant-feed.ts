// Writes the product file for Google Merchant Center from Supabase.
//
//   npm run merchant-feed                 -> exports/google-merchant-<date>.tsv
//   npm run merchant-feed -- my-file.tsv  -> that path
//
// Reads SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY (only to
// build the photos' public URLs) and SITE_URL from .env. Upload the file in
// Merchant Center → Products → Add product source → Add products from a file →
// Upload a file from your computer, with the language set to Spanish.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';

import { listCategories, listProducts } from '../server/services/catalog';
import { type FeedCategory, type FeedProduct, feedWarnings, merchantFeed } from '../server/services/merchantFeed';
import { getSettings } from '../server/services/settings';

async function main() {
  const site = process.env.SITE_URL?.trim().replace(/\/+$/, '');
  if (!site) throw new Error('Falta SITE_URL en .env (la dirección pública de la tienda).');

  const date = new Date().toISOString().slice(0, 10);
  const out = resolve(process.argv[2] ?? `exports/google-merchant-${date}.tsv`);

  const [products, categories, settings] = await Promise.all([listProducts({}), listCategories(), getSettings()]);
  const feedProducts = products as unknown as FeedProduct[];

  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, merchantFeed(site, feedProducts, categories as unknown as FeedCategory[], settings));

  console.log(`${feedProducts.length} productos -> ${out}`);
  const free = settings.free_shipping_threshold_cents;
  console.log(
    `Envío: ${(settings.shipping_flat_cents / 100).toFixed(2)} €` +
      (free != null ? `, gratis desde ${(free / 100).toFixed(2)} €` : ''),
  );
  const warnings = feedWarnings(feedProducts);
  if (warnings.length) console.log(`\nA revisar (${warnings.length}):\n- ${warnings.join('\n- ')}`);
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : error);
  process.exit(1);
});
