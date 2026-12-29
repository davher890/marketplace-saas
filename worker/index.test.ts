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
  assert.equal(apiPath('/privacidad'), 'seo/privacy');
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
  // The privacy policy's former address only redirects.
  assert.equal(apiPath('/privacidad.html'), null);
  assert.equal(apiPath('/privacidad/'), null);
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
  for (const path of ['/nosotros', '/nosotros/', '/preguntas-frecuentes', '/preguntas-frecuentes/', '/privacidad', '/privacidad/', '/privacidad.html']) {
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
  for (const path of ['/nosotros', '/preguntas-frecuentes', '/privacidad', '/nosotros/cabecera.jpg', '/cart/', '/', '/nosotros//', '/toString', '/__proto__']) {
    assert.equal(at(path), null, path);
  }
});

test('slashRedirect: the privacy policy moves to /privacidad, query kept', () => {
  const at = (path: string) => slashRedirect(new URL(`https://shop.example${path}`));
  assert.equal(at('/privacidad.html'), 'https://shop.example/privacidad');
  assert.equal(at('/privacidad/'), 'https://shop.example/privacidad');
  assert.equal(at('/privacidad.html?utm_source=play&x=1'), 'https://shop.example/privacidad?utm_source=play&x=1');
  assert.equal(at('/privacidad/?a=1'), 'https://shop.example/privacidad?a=1');
  for (const path of ['/privacidad', '/privacidad.htm', '/privacidad.html/', '/privacidad//']) {
    assert.equal(at(path), null, path);
  }
});

test('the Worker answers /privacidad.html (Google Play\'s link) with a 301 to /privacidad', async () => {
  const env = { ASSETS: { fetch: async () => assert.fail('no static file for a redirect') } };
  // Browsers never send the #fragment (e.g. #eliminar-cuenta) and carry it over the redirect.
  const response = await worker.fetch(new Request('https://shop.example/privacidad.html?from=play'), env);
  assert.equal(response.status, 301);
  assert.equal(response.headers.get('Location'), 'https://shop.example/privacidad?from=play');
  assert.equal(response.headers.get('X-Frame-Options'), 'DENY');
  const slash = await worker.fetch(new Request('https://shop.example/privacidad/'), env);
  assert.equal(slash.status, 301);
  assert.equal(slash.headers.get('Location'), 'https://shop.example/privacidad');
  assert.equal(response.headers.get('Cache-Control'), 'public, max-age=86400');
  // HEAD (link checkers, some crawlers) gets the same redirect.
  const head = await worker.fetch(new Request('https://shop.example/privacidad.html', { method: 'HEAD' }), env);
  assert.equal(head.status, 301);
  assert.equal(head.headers.get('Location'), 'https://shop.example/privacidad');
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

test('wrangler.jsonc runs the Worker\'s daily job once a day, off the hour', () => {
  const config = readFileSync(join(__dirname, '..', 'wrangler.jsonc'), 'utf8');
  const [, minute] = /"crons": \["(\d+) \d+ \* \* \*"\]/.exec(config) ?? assert.fail('one daily cron');
  assert.notEqual(Number(minute), 0);
  assert.equal(typeof worker.scheduled, 'function');
});
