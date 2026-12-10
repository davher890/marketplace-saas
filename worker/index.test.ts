import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

import { apiPath, isAppRoute, SECURITY_HEADERS } from './index';

test('apiPath sends the same URLs to the API as vercel.json', () => {
  assert.equal(apiPath('/api/catalog/products'), 'catalog/products');
  assert.equal(apiPath('/api'), '');
  assert.equal(apiPath('/'), 'seo/home');
  assert.equal(apiPath('/c/bolsos'), 'seo/c/bolsos');
  assert.equal(apiPath('/product/bolso-azul'), 'seo/product/bolso-azul');
  assert.equal(apiPath('/robots.txt'), 'seo/robots.txt');
  assert.equal(apiPath('/sitemap.xml'), 'seo/sitemap.xml');
  assert.equal(apiPath('/llms.txt'), 'seo/llms.txt');
  assert.equal(apiPath('/preguntas-frecuentes'), 'seo/faq');
});

test('apiPath leaves the app files and routes to the static assets', () => {
  assert.equal(apiPath('/main.dart.js'), null);
  assert.equal(apiPath('/app.html'), null);
  assert.equal(apiPath('/cart'), null);
  assert.equal(apiPath('/c/bolsos/extra'), null);
  assert.equal(apiPath('/apifoo'), null);
});

test('worker/_headers has the same security headers as the Worker', () => {
  const file = readFileSync(join(__dirname, '_headers'), 'utf8');
  const headers = Object.fromEntries(
    file
      .split('\n')
      .filter((line) => /^\s+\S/.test(line))
      .map((line) => {
        const [key, ...value] = line.trim().split(': ');
        return [key, value.join(': ')];
      }),
  );
  assert.deepEqual(headers, SECURITY_HEADERS);
});

test('isAppRoute: app pages are served as the app, anything else is a 404', () => {
  for (const path of ['/', '/cart', '/cart/', '/checkout', '/login', '/buscar', '/orders', '/orders/abc', '/admin', '/admin/products/new']) {
    assert.ok(isAppRoute(path), path);
  }
  for (const path of ['/blog', '/about', '/no-existe', '/c/bolsos/extra', '/orders/a/b', '/index.html', '/administrador']) {
    assert.ok(!isAppRoute(path), path);
  }
});
