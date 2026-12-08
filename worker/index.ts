// Cloudflare Pages worker serving the whole site: the API, the pages for search
// engines and the Flutter web app (the static files in app/build/web).
// scripts/cloudflare-build.sh bundles it as app/build/web/_worker.js. It does
// what vercel.json does on Vercel: the same rewrites to the API and the same
// security headers. Config in wrangler.jsonc.
import { handle } from '../server/handler';

interface Env {
  /** The Flutter web build: the static files Pages serves. */
  ASSETS: { fetch(request: Request): Promise<Response> };
}

const SECURITY_HEADERS: Record<string, string> = {
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'Strict-Transport-Security': 'max-age=63072000; includeSubDomains',
  'X-Frame-Options': 'DENY',
  'Content-Security-Policy': "frame-ancestors 'none'",
  'Cross-Origin-Opener-Policy': 'same-origin-allow-popups',
};

/**
 * The API path a request goes to, as `__path` (what vercel.json's rewrites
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

  // A real file, or else the app page: the app routes the rest itself.
  const asset = await env.ASSETS.fetch(request);
  if (asset.status !== 404) return asset;
  url.pathname = '/app.html';
  url.search = '';
  return env.ASSETS.fetch(new Request(url, { method: request.method, headers: request.headers }));
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const response = await route(request, env);
    const withHeaders = new Response(response.body, response);
    for (const [key, value] of Object.entries(SECURITY_HEADERS)) withHeaders.headers.set(key, value);
    return withHeaders;
  },
};
