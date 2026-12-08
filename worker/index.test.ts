import assert from 'node:assert/strict';
import test from 'node:test';

import { apiPath } from './index';

test('apiPath sends the same URLs to the API as vercel.json', () => {
  assert.equal(apiPath('/api/catalog/products'), 'catalog/products');
  assert.equal(apiPath('/api'), '');
  assert.equal(apiPath('/'), 'seo/home');
  assert.equal(apiPath('/c/bolsos'), 'seo/c/bolsos');
  assert.equal(apiPath('/product/bolso-azul'), 'seo/product/bolso-azul');
  assert.equal(apiPath('/robots.txt'), 'seo/robots.txt');
  assert.equal(apiPath('/sitemap.xml'), 'seo/sitemap.xml');
});

test('apiPath leaves the app files and routes to the static assets', () => {
  assert.equal(apiPath('/main.dart.js'), null);
  assert.equal(apiPath('/app.html'), null);
  assert.equal(apiPath('/cart'), null);
  assert.equal(apiPath('/c/bolsos/extra'), null);
  assert.equal(apiPath('/apifoo'), null);
});
