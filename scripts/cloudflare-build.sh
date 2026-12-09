#!/usr/bin/env bash
# Builds the site for Cloudflare Workers (wrangler.jsonc): the same Flutter web
# build as on Vercel, plus what Cloudflare's static file serving needs.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash scripts/vercel-build.sh

WEB="app/build/web"
# No index.html: app routes without a file (e.g. /cart) and unknown addresses
# go to the Worker (worker/index.ts), which serves app.html or a 404 page.
# Security headers for the static files (the Worker adds them to its own responses).
cp worker/_headers "$WEB/_headers"
