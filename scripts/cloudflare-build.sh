#!/usr/bin/env bash
# Builds the site for Cloudflare Pages: the Flutter web app (the same build as
# on Vercel) plus the API bundled as app/build/web/_worker.js, which Pages runs
# for every request ("advanced mode", see worker/index.ts).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash scripts/vercel-build.sh

# node:* modules come from the runtime (nodejs_compat in wrangler.jsonc).
# Workers can't send SMTP, so nodemailer is swapped for a stub: emails go
# through Resend there (server/services/email.ts).
npx esbuild worker/index.ts \
  --bundle \
  --format=esm \
  --platform=neutral \
  --target=es2022 \
  --main-fields=module,main \
  --conditions=worker,browser \
  --external:'node:*' \
  --alias:nodemailer=./worker/no-smtp.ts \
  --outfile=app/build/web/_worker.js
