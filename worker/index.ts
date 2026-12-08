// Cloudflare Worker serving the API and the pages for search engines; the
// Flutter app's files are served by Cloudflare directly (wrangler.jsonc →
// assets). Together they do what vercel.json does on Vercel: the same rewrites
// to the API and the same security headers.
import { handle } from '../server/handler';
import { setAppShellSource } from '../server/services/seo';

interface Env {
  /** The Flutter web build (wrangler.jsonc → assets). */
  ASSETS: { fetch(request: Request): Promise<Response> };
}

/** Keep in sync with worker/_headers (static files) and vercel.json. */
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
 * send these URLs to the Worker), as `__path` (what vercel.json's rewrites
 * pass), or null for the app's static files.
 */
export function apiPath(pathname: string): string | null {
  if (pathname === '/api' || pathname.startsWith('/api/')) return pathname.slice('/api/'.length);
  if (pathname === '/') return 'seo/home';
  const page = /^\/(c|product)\/([^/]+)\/?$/.exec(pathname);
  if (page) return `seo/${page[1]}/${page[2]}`;
  if (pathname === '/robots.txt' || pathname === '/sitemap.xml') return `seo${pathname}`;
  return null;
}

async function route(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const path = apiPath(url.pathname);
  if (path !== null) {
    url.searchParams.set('__path', path);
    url.pathname = '/api';
    return handle(new Request(url, request));
  }

  // e.g. /c/bolsos/extra: a file if there is one, or else the app.
  return env.ASSETS.fetch(request);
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
};
