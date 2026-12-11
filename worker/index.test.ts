import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

import worker, { apiPath, isAppRoute, SECURITY_HEADERS, slashRedirect } from './index';

test('apiPath sends the API and the page URLs to the API', () => {
  assert.equal(apiPath('/api/catalog/products'), 'catalog/products');
  assert.equal(apiPath('/api'), '');
  assert.equal(apiPath('/'), 'seo/home');
  assert.equal(apiPath('/c/bolsos'), 'seo/c/bolsos');
  assert.equal(apiPath('/product/bolso-azul'), 'seo/product/bolso-azul');
  assert.equal(apiPath('/robots.txt'), 'seo/robots.txt');
  assert.equal(apiPath('/sitemap.xml'), 'seo/sitemap.xml');
  assert.equal(apiPath('/llms.txt'), 'seo/llms.txt');
  assert.equal(apiPath('/preguntas-frecuentes'), 'seo/faq');
  assert.equal(apiPath('/nosotros'), 'seo/about');
  assert.equal(apiPath('/privacidad.html'), 'seo/privacy');
});

test('apiPath leaves the app files and routes to the static assets', () => {
  assert.equal(apiPath('/main.dart.js'), null);
  assert.equal(apiPath('/app.html'), null);
  assert.equal(apiPath('/cart'), null);
  assert.equal(apiPath('/c/bolsos/extra'), null);
  assert.equal(apiPath('/apifoo'), null);
  // The about page's photos are static files.
  assert.equal(apiPath('/nosotros/cabecera.jpg'), null);
  assert.equal(apiPath('/nosotros/ruth-gallego.jpg'), null);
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

test('wrangler.jsonc runs the Worker first for the pages and their slash URLs, not for the photos', () => {
  const config = readFileSync(join(__dirname, '..', 'wrangler.jsonc'), 'utf8');
  const list = JSON.parse(config.match(/"run_worker_first":\s*(\[[^\]]*\])/)![1]) as string[];
  for (const path of ['/nosotros', '/nosotros/', '/preguntas-frecuentes', '/preguntas-frecuentes/', '/privacidad.html']) {
    assert.ok(list.includes(path), path);
  }
  // No wildcard under /nosotros/: its photos are static files.
  assert.ok(!list.some((pattern) => pattern.startsWith('/nosotros/') && pattern !== '/nosotros/'));
});

test('slashRedirect: the standalone pages lose their trailing slash, query kept', () => {
  const at = (path: string) => slashRedirect(new URL(`https://shop.example${path}`));
  assert.equal(at('/nosotros/'), 'https://shop.example/nosotros');
  assert.equal(at('/preguntas-frecuentes/'), 'https://shop.example/preguntas-frecuentes');
  assert.equal(at('/nosotros/?utm_source=ig&x=1'), 'https://shop.example/nosotros?utm_source=ig&x=1');
  for (const path of ['/nosotros', '/preguntas-frecuentes', '/nosotros/cabecera.jpg', '/cart/', '/', '/nosotros//']) {
    assert.equal(at(path), null, path);
  }
});

test('the Worker answers /nosotros/ with a 301 to /nosotros, with the security headers', async () => {
  const env = { ASSETS: { fetch: async () => assert.fail('no static file for a redirect') } };
  const response = await worker.fetch(new Request('https://shop.example/nosotros/?a=1'), env);
  assert.equal(response.status, 301);
  assert.equal(response.headers.get('Location'), 'https://shop.example/nosotros?a=1');
  assert.equal(response.headers.get('X-Frame-Options'), 'DENY');
  const faq = await worker.fetch(new Request('https://shop.example/preguntas-frecuentes/'), env);
  assert.equal(faq.status, 301);
  assert.equal(faq.headers.get('Location'), 'https://shop.example/preguntas-frecuentes');
});
