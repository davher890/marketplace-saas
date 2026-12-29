// Cloudflare Worker serving the API and the pages for search engines; the
// Flutter app's files are served by Cloudflare directly (wrangler.jsonc →
// assets), with the same security headers (worker/_headers).
import { handle } from '../server/handler';
import { runDailyJob } from '../server/services/marketing';
import { setAppShellSource } from '../server/services/seo';

interface Env {
  /** The Flutter web build (wrangler.jsonc → assets). */
  ASSETS: { fetch(request: Request): Promise<Response> };
}

/** Keep in sync with worker/_headers (static files). */
export const SECURITY_HEADERS: Record<string, string> = {
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'Strict-Transport-Security': 'max-age=63072000; includeSubDomains',
  'X-Frame-Options': 'DENY',
  'Content-Security-Policy': "frame-ancestors 'none'",
  'Cross-Origin-Opener-Policy': 'same-origin-allow-popups',
};

/**
 * The API path a request goes to (wrangler.jsonc → run_worker_first must
 * send these URLs to the Worker), as `__path` (read by server/handler.ts),
 * or null for the app's static files.
 */
export function apiPath(pathname: string): string | null {
  if (pathname === '/api' || pathname.startsWith('/api/')) return pathname.slice('/api/'.length);
  if (pathname === '/') return 'seo/home';
  const page = /^\/(c|product)\/([^/]+)\/?$/.exec(pathname);
  if (page) return `seo/${page[1]}/${page[2]}`;
  if (pathname === '/robots.txt' || pathname === '/sitemap.xml') return `seo${pathname}`;
  if (pathname === '/llms.txt') return 'seo/llms.txt';
  if (pathname === '/preguntas-frecuentes') return 'seo/faq';
  // Only the page: its photos (/nosotros/*.jpg) are static files.
  if (pathname === '/nosotros') return 'seo/about';
  if (pathname === '/privacidad') return 'seo/privacy';
  return null;
}

/**
 * Addresses that moved, to their page's one address: the standalone pages
 * with a trailing slash, and the privacy policy's former static file
 * (Google Play and older app versions link to /privacidad.html).
 */
const REDIRECTS: Record<string, string> = {
  '/nosotros/': '/nosotros',
  '/preguntas-frecuentes/': '/preguntas-frecuentes',
  '/privacidad/': '/privacidad',
  '/privacidad.html': '/privacidad',
};

/**
 * Where to send [url] permanently (301) so each page has one address:
 * `/nosotros/` → `/nosotros`, `/privacidad.html` → `/privacidad`, keeping the
 * query string (browsers keep the #fragment). Null otherwise. Only exact
 * paths: `/nosotros/cabecera.jpg` is a static file.
 */
export function slashRedirect(url: URL): string | null {
  if (!Object.hasOwn(REDIRECTS, url.pathname)) return null;
  const target = new URL(url);
  target.pathname = REDIRECTS[url.pathname];
  return target.toString();
}

/**
 * Whether the Flutter app has a page at [pathname] (app/lib/core/router.dart):
 * served as the app. Any other address that isn't a file gets a 404 page,
 * so search engines don't index made-up URLs as copies of the shop.
 */
export function isAppRoute(pathname: string): boolean {
  const path = pathname.length > 1 ? pathname.replace(/\/$/, '') : pathname;
  return (
    ['/', '/buscar', '/cart', '/checkout', '/login', '/reset-password', '/profile', '/orders', '/admin'].includes(path) ||
    /^\/(c|product|orders)\/[^/]+$/.test(path) ||
    path.startsWith('/admin/')
  );
}

async function route(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const redirect = slashRedirect(url);
  // A day in caches: permanent for search engines, yet browsers don't keep it
  // forever if an address ever changes again.
  if (redirect) return new Response(null, { status: 301, headers: { Location: redirect, 'Cache-Control': 'public, max-age=86400' } });
  const path = apiPath(url.pathname);
  if (path !== null) {
    url.searchParams.set('__path', path);
    url.pathname = '/api';
    return handle(new Request(url, request));
  }

  // Static files are served before the Worker runs; here only addresses
  // that are not a file (wrangler.jsonc → not_found_handling: none).
  if (request.method !== 'GET' && request.method !== 'HEAD') return env.ASSETS.fetch(request);
  if (isAppRoute(url.pathname)) return env.ASSETS.fetch(new Request(new URL('/app.html', url), request));
  const notFound = new URL('/api', url);
  notFound.searchParams.set('__path', 'seo/not-found');
  notFound.searchParams.set('path', url.pathname);
  return handle(new Request(notFound, request));
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    // The page the SEO routes fill in, straight from the static files.
    setAppShellSource(() => env.ASSETS.fetch(new Request(new URL('/app.html', request.url))));
    const response = await route(request, env);
    const withHeaders = new Response(response.body, response);
    for (const [key, value] of Object.entries(SECURITY_HEADERS)) withHeaders.headers.set(key, value);
    return withHeaders;
  },

  /** Once a day (wrangler.jsonc → triggers). */
  async scheduled(): Promise<void> {
    await runDailyJob();
  },
};
