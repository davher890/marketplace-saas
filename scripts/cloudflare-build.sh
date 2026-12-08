#!/usr/bin/env bash
# Builds the site for Cloudflare Workers (wrangler.jsonc): the same Flutter web
# build as on Vercel, plus what Cloudflare's static file serving needs.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash scripts/vercel-build.sh

WEB="app/build/web"
# Cloudflare answers app routes without a file (e.g. /cart) with index.html
# ("single-page-application" in wrangler.jsonc). "/" itself still goes to the
# Worker, which renders it for search engines.
cp "$WEB/app.html" "$WEB/index.html"
# Security headers for the static files (the Worker adds them to its own responses).
cp worker/_headers "$WEB/_headers"
