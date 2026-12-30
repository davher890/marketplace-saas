# Doña Galleta

Product and order management for Doña Galleta: a storefront for customers and an
admin panel for products and orders. The same Flutter app runs on the web and on Android.

| Part | Tech | Folder |
| --- | --- | --- |
| App (web + Android) | Flutter, Riverpod, go_router | [`app/`](app/) |
| API (all business logic) | TypeScript on a Cloudflare Worker, supabase-js, zod | [`server/`](server/), [`worker/index.ts`](worker/index.ts) |
| Database, auth, storage | Supabase (Postgres) | [`supabase/`](supabase/) |

## Run locally

First time only: create `.env` (repository root) and `app/env.json` as described in
[Setup](#setup), then install the dependencies:

```bash
npm install
cd app && flutter pub get
```

Then use two terminals.

**Terminal 1: API** (repository root), on `http://localhost:3000/api`:

```bash
npm run dev:api
```

It logs one line per request, the error message of failed requests, and a warning
when a browser origin isn't in `ALLOWED_ORIGINS`. Restart it after changing `.env`.

**Terminal 2: web app**, on `http://localhost:8000`:

```bash
cd app
flutter run -d chrome --web-port 8000 --dart-define-from-file=env.json
```

In the Flutter terminal, `r` hot-reloads, `R` restarts the app and `q` quits.
The port must match `ALLOWED_ORIGINS` in `.env` (`http://localhost:8000`).

**Android** (emulator or device) instead of the web:

```bash
cd app
flutter run -d android --dart-define-from-file=env.json
```

On Android, `localhost` is the phone itself. Point `API_BASE_URL` in `app/env.json`
to the deployed site (`https://shop.xn--doagalleta-u9a.es`), or to `http://10.0.2.2:3000` when using the emulator.

**Install a release build on a phone** (no hot reload, faster app). `flutter install`
only installs an APK that is already built, and it uninstalls the old version
first, so build it before installing:

```bash
cd app
flutter devices                                                # find the device id
flutter build apk --release --dart-define-from-file=env.json   # → build/app/outputs/flutter-apk/app-release.apk
flutter install --release
```

- Rebuild after every code change or `env.json` change: the values are baked into the APK.
- Release builds only allow HTTPS, so `API_BASE_URL` must be the deployed site
  (plain `http://`, such as `10.0.2.2`, only works in debug builds).
- The APK is signed with the Google Play upload key when `app/android/key.properties`
  exists, and with the debug key otherwise (see [Publish on Google Play](#5-publish-on-google-play)).
  The installed app keeps its data only while the key stays the same: switching keys
  needs an uninstall first.
- To update the app without losing its data (same key), install the APK with
  `adb install -r build/app/outputs/flutter-apk/app-release.apk` instead of `flutter install`.
- The Android build uses Gradle 9.5.0 (`app/android/gradle/wrapper/gradle-wrapper.properties`),
  the Android Gradle Plugin 9.3.1 and Kotlin 2.4.20 (`app/android/settings.gradle.kts`), the
  versions Flutter 3.50 asks for. When a Flutter update rejects or warns about them, raise them
  there.

**Checks**:

```bash
npm run typecheck && npm test                # API
cd app && flutter analyze && flutter test    # app
```

## Architecture

```
Flutter app ──(everything: data, sign in, sessions; Bearer <access token>)──► API (Worker) ──(supabase-js)──► Supabase REST / Auth / Storage
     │                                     ├─ publishable key (public catalog, sign in, RLS applies)
     │                                     ├─ as the user (their token, RLS applies)
     │                                     └─ service role (admin, orders, stock), after its own checks
     ├──(admin image upload: Supabase SDK, signed upload from the API)──► Supabase Storage
     └──(image files: the public URLs the API returns)──────────────────► Supabase Storage
```

- **The database only stores data.** It has no functions or triggers.
- **The API owns every rule:** profiles, carts, checkout, stock, order statuses and
  history, `updated_at`, product and image management, permissions.
- **The API only talks to Supabase through supabase-js**, with the same three clients
  as `the-horse-tracker-api` ([`server/supabase.ts`](server/supabase.ts)):
  - `supabase()`: publishable key, to verify tokens and read public data;
  - `supabaseForUser(token)`: runs as the caller, so **RLS applies** to their profile,
    cart and orders;
  - `supabaseAdmin()`: secret key, for what a customer must never do with their own
    token (create orders, change stock, admin panel), always after `requireAdmin` or
    an ownership check.
- **The app only talks to the API**: data (the public catalog included), sign in and
  sessions (`/api/auth/*`). Changing the database or the auth provider means
  changing the API, not publishing a new app. The exception is uploading product
  images, which uses the Supabase SDK in a single file (see Images below); images
  load from the URLs the API returns.
- **Sessions** ([`lib/core/auth.dart`](app/lib/core/auth.dart)): the app stores the
  access and refresh tokens with `flutter_secure_storage` (Android Keystore,
  encrypted on the web), renews the access token a minute before it expires (or
  after a 401) through `/api/auth/refresh`, and sends it as `Bearer` to the API.
  Email links (confirm account, recover password) go through Supabase and land on
  the web app with the session in the URL fragment, which the app reads on start-up
  and then removes from the address bar.
- **Images**: two files know the storage provider (Supabase Storage), one per side.
  Moving to S3, R2, Cloudinary... means rewriting those two (and copying the files
  over).
  - API: [`server/services/images.ts`](server/services/images.ts) signs uploads,
    builds public URLs and deletes files. The database keeps each image's
    `storage_path`, and URLs are built from it when reading.
  - App: [`product_image_repository.dart`](app/lib/repositories/product_image_repository.dart)
    uploads, links and deletes images. It's the only file in the app that uses the
    Supabase SDK (`uploadBinaryToSignedUrl`), including its configuration.
- **RLS** ([`…03_rls_policies.sql`](supabase/migrations/20261104000003_rls_policies.sql)):
  anyone reads the active catalog; each user reads and writes only their own
  profile (never the `role` column) and cart, and reads only their own orders.
  Nobody but the service role writes orders or the catalog.

## Data model

```
auth.users ─1:1─ profiles (role: customer | admin)
     ├─1:N─ push_devices (admins' phones, for notifications)
     ├─1:N─ marketing_consent_events (proof of each yes / no to promotional emails)
     │
     ├─1:1─ carts ─1:N─ cart_items ──N:1─┐
     │                                   │
     └─1:N─ orders ─1:N─ order_items     │
              └─1:N─ order_status_history│
                                         ▼
categories ─N:M─ products ─1:N─ product_variants
  (tree)  (product_categories) └─1:N─ product_images
shop_settings (single row: shipping cost, free-shipping threshold, contact)
coupons ─1:N─ orders (coupon_id, coupon_code, discount_cents)
```

- **Money** is stored as integer cents (EUR).
- **Categories**: a product can be listed in several categories (`product_categories`).
  `products.category_id` is its main one (shown in the admin list) and is always
  among them. A category page lists the products of the category and its
  sub-categories.
- **Variants**: every product has at least one variant; customers buy variants.
  `options` is a JSON object such as `{"Talla": "2 años"}`. A variant can override the
  product price. `stock = NULL` means *made to order* (stock not tracked).
- **Customizable products** accept a custom text (e.g. a baby's name), stored on the
  cart line and copied to the order line.
- **Choice lists** (`products.choice_fields`, e.g. `[{"label": "Color del lazo",
  "options": ["Rojo", "Azul"]}]`): the customer picks one value from each list. They
  don't change the price or the stock (use variants for that). The picked values go
  in the same `customization` text, before the custom text, e.g.
  "Color del lazo: Azul · Lucía".
- **Stock** is never shown to customers as a number: the product page only says
  "Agotado" or, when stock isn't tracked, "Hecho por encargo".
- **Product page text** (name, price and description) can be selected and copied:
  drag or double-click with a mouse, long-press on a phone. The app is in Spanish,
  Flutter's own texts included (the copy menu, dialogs, pickers), through
  `flutter_localizations` ([`app/lib/core/locale.dart`](app/lib/core/locale.dart)).
- **Orders** copy product name, variant, SKU and price, so later catalog edits don't
  change past orders. Every status change is logged in `order_status_history`.
- **Slugs** are stored lower-case and **SKUs** upper-case by the API, so uniqueness
  doesn't depend on how they were typed.

## Business rules (in `server/services/`)

| Rule | Where |
| --- | --- |
| Profile created on first sign in (from `user_metadata.full_name`), as the user | `profiles.ts` |
| Cart: one per user, lines merged per variant + customization, max 99, stock checked, customization required only for customizable products | `cart.ts` |
| Checkout: prices re-read from the catalog, stock reserved per variant across lines, shipping from settings, order written, ordered lines removed from the cart. If a step fails, the order is deleted and the stock given back | `orders.ts` |
| Status changes: only applied if the order still has the status that was read (so two changes can't both win), logged with who/when, `shipped_at` stamped, cancelled orders are final. Statuses: received → processing → ready → shipped → delivered, or cancelled | `orders.ts` |
| Payment is not a status: `paid_at` (null = not paid), set by hand from the admin order page (`{paid: true\|false}`) and later by the payment gateway. Marking an order paid emails the customer | `orders.ts`, `orderEmails.ts` |
| Customers cancel only their own orders that are still *received* and not paid; admins any order | `orders.ts` |
| Stock: compare-and-swap updates (`… where stock = <value read>`, retried), so concurrent checkouts can't oversell | `stock.ts` |
| Duplicating a product: the copy is hidden until reviewed, its variants have no SKU (SKUs are unique), and stored photos are copied, so deleting either product never removes the other's files. A failed copy is deleted again | `products.ts`, `images.ts` |
| Products saved with their variants; slug, SKUs and variant ownership validated before writing anything | `products.ts` |
| Product and category description formatting: a small Markdown subset, `**negrita**`, `*cursiva*`, `__subrayado__` (`\*`, `\_`, `\\` for a literal mark). A mark without its pair is shown as typed, so plain-text descriptions look the same, and nothing in it is HTML. The admin form has B / I / U buttons (and Ctrl/⌘+B, I, U) with a preview; the shop shows the formatting; the API saves it with Windows line ends and control characters removed. Search, the page description, Open Graph and schema.org use it without marks; the SEO HTML shows it as escaped `<strong>`, `<em>`, `<u>`. The server (`richText.ts`) and the app (`rich_text.dart`) parse it the same way | `richText.ts`, `products.ts`, app `rich_text.dart` |
| Categories: two levels (menu + dropdowns), unique slug, a parent must be a main category, new ones go last, reordered by swapping with a sibling. Deleting is refused while a category has products or sub-categories (deactivate it to hide it). The description (up to 3000 characters) takes the same formatting as product descriptions; the shop shows its first paragraph under the title and the rest below the products. An optional *Título para Google* (`seo_title`, up to 70) is the page's title instead of the name. The SEO HTML lists the products with their first photo (named after the product, lazy-loaded) | `categories.ts`, `seo.ts`, app `category_screen.dart` |
| Images: uploaded straight to Storage with a signed upload from the API (JPG/PNG/WEBP/GIF only, into the product's folder), public URLs built from `storage_path` when reading, files deleted with the image or product | `images.ts` |
| Sign in, sign up, sessions: Supabase Auth called only from the API, with a new client per call. Errors keep Supabase's code (`invalid_credentials`...) for the app to show in Spanish. Password recovery answers the same for any email | `sessions.ts` |
| Search: `?q=` keeps the products whose name or description has every word of the text, ignoring accents and case ("balsamo" finds "Bálsamo"). Products matching by name come first, then those matching by description, each in the chosen order. Only products in at least one visible category show up: not those in no category, or only in hidden ones (a category is hidden when it or its parent is inactive). The app's `/buscar` page keeps the text in the URL | `catalog.ts` |
| Admin warnings: every admin page warns while some product has no category (it doesn't show in the shop's menus or search) or no photo, with a "Revisar" button to the product list filtered to them (`?sin_categoria=1`, `?sin_foto=1`) | app `admin_shell.dart` |
| Choice lists: every list needs a value, and it must be one of its options. The values are stored on the cart line with the custom text | `cart.ts` |
| Storefront product lists: cheapest first by default (lowest active variant price), or by price descending or name (Spanish alphabetical order, accents ignored). The category page keeps the choice in the URL (`?orden=nombre`) | `catalog.ts` |
| Shipping: flat rate, free above a threshold | `settings.ts` |
| Sharing a product: a *Compartir* button below «Añadir al carrito» on the product page sends `Mira lo que he visto en Doña Galleta: <nombre>` and the product's link (`<site>/product/<slug>`) on the next line. On the web (*Compartir por WhatsApp*) it opens WhatsApp (`https://wa.me/?text=…`: WhatsApp Web on a computer, the app on a phone); in the Android app (*Compartir*), the system share sheet | app `core/share.dart`, `product_screen.dart` |
| Coupons: a unique code (stored in capitals, typed in any case), valid from one day to another, both included, in Spain's calendar, and switchable off. *Una vez por usuario*: each customer can use it on one order (cancelled orders don't count). *Una vez por compra*: usable on any number of orders. An order takes one coupon at most. The discount is an amount in euros, a percentage, or free shipping, and it comes off the final price (products + shipping) without going below 0. The API checks the coupon again and works out the discount when the order is placed; a coupon that gives nothing (free shipping on a pickup order) is refused. Orders keep the code and the amount (`coupon_code`, `discount_cents`, `total = subtotal + shipping - discount`), shown in the order, the emails and the CSV export | `coupons.ts`, `orders.ts` |
| Costs (admin only): each product has a cost, a supplier and a box size (S, M, L), and a variant may have its own cost (like the price). Suppliers (name and the cost of picking an order up from them) and box prices (0,25 / 0,50 / 1,00 € to start) are set in *Ajustes*. An article's cost is unit cost × quantity + one box; an order's cost adds each supplier's transport once, however many of its articles come from it. Costs are saved with each order line when the order is placed (`order_item_costs`), so later changes don't alter past orders; older orders are worked out with today's costs. Costs live in their own tables with no RLS policies, since the catalog and the customers' orders are readable by customers | `costs.ts`, app `order_widgets.dart` |
| New order: a push notification to every admin's Android device, and an email to the shop's mailbox and every admin (reply goes to the customer) and to the customer. A failed notification or email never fails the checkout; devices FCM no longer knows are removed | `push.ts`, `orderEmails.ts` |
| Status change: the customer gets an email for in preparation, ready, shipped, delivered and cancelled (not for going back to received), and another when the order is marked paid | `orders.ts`, `orderEmails.ts` |
| Admin summary (*Resumen*): orders received / in preparation / ready / shipped, unpaid orders and their total, and for the chosen period (this month, last 3 months, this year, all) the amount billed (paid, not cancelled orders), average order, delivered / cancelled, shipping vs pickup, a table per month (Spain's time zone, each month downloadable as a CSV file: a browser download on the web, the share sheet on Android; *Columnas del Excel* picks which columns the file has and in what order, saved for the shop in `shop_settings.order_export_columns`) and the 5 best sellers. The order list is split into *En curso*, *Históricos* and *Sin pagar* (`?vista=`, `?estado=`) | `orderSummary.ts`, app `admin_summary_screen.dart` |
| Profile: name, phone and birth date editable (phone validated); email fixed | `profiles.ts` |
| Promotional emails: only to customers who accept them, for the account's email. Sign up and checkout ask a Yes/No question that must be answered (nothing is selected beforehand); checkout only asks customers who haven't accepted yet, and a "no" there changes nothing. *Mi perfil* has a checkbox (never ticked beforehand). Each yes or no is saved with its date, origin and accepted text, and copied to Resend. Resend's webhook can only withdraw consent. The history is kept for 3 years after the account is deleted, then purged. See [Promotional emails](#promotional-emails) | `marketing.ts`, app `marketing_consent.dart` |
| Password change: needs the current password, except within an hour of opening a recovery link. Supabase then ends every session of the user, so the API returns a new one for this device. Deleting the account also asks for the password | `sessions.ts`, `profiles.ts` |

## Setup

### 1. Supabase

1. Create a project at [supabase.com](https://supabase.com).
2. Run the SQL files in `supabase/migrations/`, in order, in the SQL editor
   (or with `supabase db push`):
   - `…01_initial_schema.sql`: tables and indexes.
   - `…02_defaults_and_storage.sql`: the default settings row and the
     `product-images` bucket.
   - `…03_rls_policies.sql`: Row Level Security for every table.
   - `…04_product_categories.sql`: lets a product be in several categories, and
     links existing products to their current category.
   - `…05_push_devices.sql`: the devices that get push notifications.
   - `…06_push_devices_anyone.sql`: devices without an account (anyone who opens
     the Android app).
   - `…07_product_choice_fields.sql`: choice lists on products.
   - `…08_pickup_and_madrid_shipping.sql`: store pickup and the Madrid shipping
     rate.
   - `…09_move_to_dona_galleta_schema.sql`: moves every table and type from
     `public` to the `dona_galleta` schema, where the API reads them
     (`DB_SCHEMA` in `server/supabase.ts`).
   - `…10_payment_apart_from_status.sql`: payment leaves the order statuses
     (`pending` / `paid` become `received`, delivered orders are marked paid)
     and is kept in `paid_at`.
   - `…11_online_payment.sql`: online payment (in its own pull request).
   - `…12_coupons.sql`: discount coupons, and the coupon and discount of each
     order.
   - `…13_order_export_columns.sql`: the columns of the monthly orders file
     chosen in *Columnas del Excel*.
   - `…14_product_costs.sql`: suppliers, box prices, the cost of each product
     and variant, and the costs saved with each order line. The admin
     product list reads the costs, so run it before deploying.
   - `…15_ready_status.sql`: the *Listo* (`ready`) order status.
   - `…16_category_seo_title.sql`: the categories' title for Google, and longer
     descriptions.
   - `…17_product_seo_title.sql`: the products' title for Google.
   - `…18_profile_birth_date.sql`: the customer's birth date.
   - `…19_marketing_consent.sql`: who accepted promotional emails, and the proof
     of it. `GET /api/me` reads it, so run it before deploying.

   All but the first are safe to run more than once. Once `…09` has run, don't
   re-run the earlier ones (they would create empty tables in `public` again);
   new migrations create their objects in `dona_galleta`.
3. Project Settings → Data API → **Exposed schemas**: add `dona_galleta`, so the
   API can reach the tables.
4. Authentication → URL Configuration, so the links in Supabase's emails (sign-up
   confirmation, password recovery) open the app:
   - **Site URL**: the deployed web app, `https://shop.xn--doagalleta-u9a.es`. It is
     `http://localhost:3000` by default, and links that don't name an allowed
     address (e.g. accounts created from Android) go there.
   - **Redirect URLs**: `http://localhost:8000/**` and `https://shop.xn--doagalleta-u9a.es/**`.
     The web app asks for its own address (`/` after confirming an account,
     `/reset-password` for a new password); Supabase only honors it if it's listed.

   The link signs you in on the web app wherever you open it (the session comes in
   the link itself).
5. Authentication → Rate Limits: Supabase counts sign-in and sign-up attempts per
   IP address, and every attempt now comes from the API (the Worker), so all users
   share the same limit. If people get "Demasiados intentos", raise the limits for
   sign-ins and token refreshes there.
6. Optional: load sample data with `supabase/seed.sql`.
7. Sign up in the app, then make yourself admin (see [Administrators](#administrators)).

### 2. API environment

Create `.env` in the repository root (gitignored: it holds secrets, never commit it):

```properties
SUPABASE_URL=https://<project>.supabase.co
SUPABASE_SECRET_KEY=sb_secret_...
ALLOWED_ORIGINS=http://localhost:8000
SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
API_BASE_URL=
FIREBASE_SERVICE_ACCOUNT=
SMTP_HOST=smtp.gmail.com
SMTP_PORT=465
SMTP_USER=donagalletashop@gmail.com
SMTP_PASSWORD=
SITE_URL=https://shop.xn--doagalleta-u9a.es
```

| Variable | Where to find it | Used by |
| --- | --- | --- |
| `SUPABASE_URL` | Project Settings → API | API and web build |
| `SUPABASE_SECRET_KEY` | Project Settings → API Keys → Secret keys (`sb_secret_…`). Secret | API (Auth checks, admin writes, Storage) |
| `ALLOWED_ORIGINS` | Comma-separated origins allowed to call `/api` from another origin. Only for local development | API |
| `SUPABASE_PUBLISHABLE_KEY` | Project Settings → API Keys → Publishable key (`sb_publishable_…`) | API and web build |
| `API_BASE_URL` | Leave empty: the deployed web app calls the API on its own origin | Web build |
| `FIREBASE_SERVICE_ACCOUNT` | Optional. Service account key JSON on one line, see [Push notifications](#6-push-notifications). Secret | API |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD` | Optional. The mail server for order emails, see [Emails](#8-emails). `SMTP_PASSWORD` is secret | API |
| `RESEND_API_KEY` | Optional. Sends the emails through [Resend](https://resend.com)'s HTTP API instead of SMTP (required on Cloudflare), see [Emails](#8-emails). It needs **Full access** for [promotional emails](#promotional-emails). Secret | API |
| `RESEND_TOPIC_ID` | Optional. The Topic of the promotional emails. Without it, consents are saved but not sent to Resend, see [Promotional emails](#promotional-emails) | API |
| `RESEND_SEGMENT_ID` | Optional. The Segment that customers who accept are added to; Resend only sends a broadcast to the contacts of a segment | API |
| `RESEND_WEBHOOK_SECRET` | Signing secret of Resend's webhook (`whsec_…`). Without it, unsubscribes made from an email don't reach the shop. Secret | API |
| `EMAIL_FROM` | Sender, e.g. `"Doña Galleta" <donagalletashop@gmail.com>`. With SMTP it's optional and defaults to "Doña Galleta" and `SMTP_USER`; with Resend it's required and must be on a domain verified there | API |
| `SITE_URL` | Optional. The shop's address, for the links in emails and the canonical URLs, sitemap and link previews (without it, the address the request came to) | API |

```bash
npm install
npm run dev:api        # http://localhost:3000/api
```

### 3. Run the app

Create `app/env.json` (gitignored):

```json
{
  "API_BASE_URL": "http://localhost:3000",
  "SUPABASE_URL": "https://<project>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_..."
}
```

`API_BASE_URL` is all the app needs to run. `SUPABASE_URL` and
`SUPABASE_PUBLISHABLE_KEY` (Project Settings → API) are only used to upload product
images from the admin panel.

```bash
cd app
flutter run -d chrome --web-port 8000 --dart-define-from-file=env.json
```

`env.local.json` is also gitignored, handy to keep a second set of values (e.g. local
API vs. production) and switch with `--dart-define-from-file=env.local.json`.

`API_BASE_URL` is `http://localhost:3000` locally, or the deployed site. On Android it
must always be set; on the deployed web app leave it empty to use the same origin.

### 4. Deploy to Cloudflare Workers

The site runs on Cloudflare Workers ([`wrangler.jsonc`](wrangler.jsonc)). The Worker
([`worker/index.ts`](worker/index.ts)) answers `/api/*`, `/`, the category and product
pages, the FAQ and about pages, the sitemap, `robots.txt` and `llms.txt`. The Flutter
app's files are served by Cloudflare directly (free, not counted as Worker requests).
`/nosotros/`, `/preguntas-frecuentes/` and `/privacidad/` redirect (301) to the same
address without the slash, and the privacy policy's former address `/privacidad.html`
to `/privacidad`, keeping the query string (browsers keep the `#fragment`). Any other URL
reaches the Worker too: the app's routes (such as `/cart`) get `app.html`, and
unknown addresses a 404 page. Both add the same security headers (`worker/_headers`
for the files; a test keeps them equal).

1. *Workers & Pages → Create → Workers → Import a repository*, this repository, with:
   - project name `dona-galleta` (as in `wrangler.jsonc`)
   - build command `bash scripts/cloudflare-build.sh`
   - deploy command `npx wrangler@4 deploy`
   - build variables `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (and `GTM_ID`)
   - Cloudflare builds with the Flutter version pinned in `scripts/build-web.sh`
     (`FLUTTER_VERSION`, 3.44.8), which can be older than your local one. SDK
     packages pin some dependencies (e.g. `flutter_localizations` pins `intl`), so keep
     `app/pubspec.yaml` constraints loose enough for both, or check a change with
     `FLUTTER_HOME=<path to that SDK> bash scripts/cloudflare-build.sh`.
2. In the Worker's *Settings → Variables and secrets*, add the variables from
   [API environment](#2-api-environment) (all but `ALLOWED_ORIGINS`). `SITE_URL`
   matters: `robots.txt` allows indexing only on that host, so the `*.workers.dev`
   address stays out of Google.
3. Workers can't send SMTP: emails need `RESEND_API_KEY` and `EMAIL_FROM` (see
   [Emails](#8-emails)).
4. The shop lives at `shop.doñagalleta.es`: `wrangler.jsonc` routes it to the Worker
   (custom domains don't accept internationalized names), and its DNS record must be
   **Proxied**. The Android app calls the API there too (`API_BASE_URL`), so it must
   never redirect. `www` and the bare domain redirect to `shop.` with a Cloudflare
   *Redirect Rule* (301, keeping the path), so old links and Google results land on
   the same page; `www` is kept for a future landing page.

Locally (Node 20 or later): `npm run build:cf`, then `npm run dev:cf` (reads `.env`,
or `.dev.vars` if present).

### 5. Publish on Google Play

The app ID is `es.donagalleta.app`. It can never change once the app is published.

**Upload key.** Google Play only accepts bundles signed with your upload key. It lives
outside git, in `app/android/upload-keystore.jks`, with its passwords in
`app/android/key.properties`:

```properties
storeFile=upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Keep a copy of both files somewhere safe, such as a password manager. Losing the key
doesn't lose the app (with Play App Signing, Google holds the real signing key), but
resetting it means asking Google support and waiting a few days. To create a new one:

```bash
cd app/android
keytool -genkeypair -v -keystore upload-keystore.jks -storetype PKCS12 \
  -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

**Build the bundle.** Raise the number after `+` in `app/pubspec.yaml` (`version:
1.0.0+1`) for every upload: Google Play rejects a version code it has seen before.

```bash
cd app
flutter build appbundle --release --dart-define-from-file=env.json   # → build/app/outputs/bundle/release/app-release.aab
```

`API_BASE_URL` in `env.json` must be the production URL: the bundle keeps that
value until the next upload.

**Store listing.** In Play Console:

- Icon `app/store/play/icon-512.png` and feature graphic `app/store/play/feature-graphic.png`.
  Screenshots: at least 2 phone screenshots.
- Privacy policy URL: `https://shop.xn--doagalleta-u9a.es/privacidad`
  (rendered by the Worker, [`server/services/privacy.ts`](server/services/privacy.ts)).
- Account deletion URL: `https://shop.xn--doagalleta-u9a.es/privacidad#eliminar-cuenta`.
  **Update both URLs in Play Console** to these `/privacidad` addresses: the former
  `/privacidad.html` ones (which the listing may still have) redirect there with a
  301 and keep working meanwhile.
  Users can also delete their account from *Mi perfil*.
- Data safety form:
  - Collected: email, name, phone, address, purchase history and "other user content"
    (order notes and personalisation texts). They are needed for the app to work and
    for account management, and are not shared with third parties.
  - Also collected, optional: date of birth. The email is used for marketing too, only
    for customers who accept it.
  - Data is encrypted in transit and users can request deletion.
  - No ads, analytics or location.
- Target audience: adults (18+). The shop sells gifts for children but isn't aimed at them.

New personal developer accounts must run a closed test with at least 12 testers for 14
days before publishing to production. Organisation accounts don't need to.

### 6. Push notifications

The Android app asks everyone for the notification permission when it opens, so the
shop can reach any install (e.g. with news in the future). When an order is placed,
every admin gets a notification; tapping it opens the order. The API sends them with Firebase Cloud Messaging; until Firebase
is set up, everything else works without them.

1. In the [Firebase console](https://console.firebase.google.com), create a project.
   Analytics isn't needed.
2. **Add an Android app** with package name `es.donagalleta.app`. Download
   `google-services.json` into `app/android/app/`. It isn't secret: it only says
   which Firebase project the app belongs to.
3. **Server key**: Project settings → Service accounts → *Generate new private key*.
   Paste the whole JSON file, on one line, as `FIREBASE_SERVICE_ACCOUNT` in the
   Worker's variables (as a secret) and in your local `.env`. It is secret: never commit it.
4. Run migrations `…05_push_devices.sql` and `…06_push_devices_anyone.sql` in Supabase.
5. Rebuild the app. It asks for the permission when it opens, and the device is
   registered in `push_devices`.

How it works:

- The app registers its Firebase Installation ID (FID), FCM's replacement for
  registration tokens, with `POST /api/devices`. The device is linked to whoever is
  signed in, or to nobody.
- Signing in or out registers it again, so after signing out a device no longer gets
  an admin's notices. The API deletes devices that FCM rejects.
- Before sending shop news, remember that Spanish law (LSSI) asks for consent to
  commercial messages. Allowing notifications covers it as long as the privacy policy
  says so, which it does.
- Android shows the notifications in the *Pedidos* channel (`MainActivity.kt`). If
  the app is open, a message appears at the bottom instead, with a *Ver* button.

### 7. Google Analytics and Tag Manager (web)

The web app loads Google Tag Manager, and Google Analytics 4 is set up inside it.
Tag Manager only loads after the visitor accepts analytics cookies in the app's
banner (Spanish law requires asking first), and Google Consent Mode v2 starts with
everything denied. Visitors can reopen the banner from the footer's *Cookies* link
(on the standalone pages it goes to `/?cookies`, which opens the shop with the banner
shown and then drops the parameter from the address). Without `GTM_ID`, nothing is loaded and no banner is shown. The
Android app has no analytics.

1. **Google Analytics**: create a GA4 property with a *Web* data stream for
   `https://shop.xn--doagalleta-u9a.es`. Copy its measurement ID (`G-…`). In the
   stream's *Enhanced measurement*, keep **Page changes based on browser history
   events** on: the shop is a single-page app, and that's how page views are counted
   when moving between pages.
2. **Tag Manager**: create a *Web* container and copy its ID (`GTM-…`).
   - Add a **Google tag** with the `G-…` ID, triggered on *Initialization – All
     Pages*.
   - Don't add another page-view tag: the Google tag and enhanced measurement already
     count page views.
   - Click **Submit** to publish the container.
3. **Cloudflare**: add `GTM_ID=GTM-…` to the Worker's build variables and redeploy. `scripts/build-web.sh`
   writes it into the app page (published as `app.html`) and refuses IDs that don't look like `GTM-…`.
4. **Check it**: open the shop, accept cookies, and look at GA4 → Reports → Realtime,
   or use Tag Manager's *Preview* mode.

How it works:

- The loader and consent handling live in a script in
  [`app/web/index.html`](app/web/index.html), exposed as `window.dgAnalytics`.
- The banner and the footer's *Cookies* link are in
  [`lib/core/analytics/cookie_consent.dart`](app/lib/core/analytics/cookie_consent.dart).
- The visitor's choice is stored in `localStorage` (`analytics_consent`). Rejecting
  after accepting deletes the `_ga` cookies.
- Every page shows its own address, including those opened on top of another one
  (a product from a grid or the cart, an order): `main.dart` sets go_router's
  `GoRouter.optionURLReflectsImperativeAPIs`, so `context.push` also updates the
  address and adds a history entry, and the page view is counted on
  `/product/<slug>`, not on the page before.
- The tab title (`PageTitle` in
  [`lib/widgets/common.dart`](app/lib/widgets/common.dart)), which GA4 records with
  each page view, is set only by the page on top, and again when it comes back after
  Back. A product opened from a card or the cart gets its name with the navigation,
  so the title is right from the first frame; orders are titled *Mis pedidos* and
  *Pedido #N*. Order addresses (`/orders/<id>`) reach GA4 as they are.

### 8. Emails

The API emails the shop's mailbox (the contact email in *Administración → Ajustes*)
and every admin when an order is placed (besides the push notification).
It emails the customer when they place it and whenever its status changes (in
preparation, ready, shipped, delivered, cancelled) or it is marked paid. It sends plain SMTP through the shop's
Gmail account, or through Resend's HTTP API when `RESEND_API_KEY` is set (required on
Cloudflare Workers, which can't send SMTP). Without `SMTP_HOST` or `RESEND_API_KEY`,
nothing is sent and everything else works.

With Resend: verify the shop's domain in Resend (it gives DNS records to add), create
an API key, and set `RESEND_API_KEY` and `EMAIL_FROM` (an address on that domain,
e.g. `Doña Galleta <pedidos@xn--doagalleta-u9a.es>`; in `.env`, without quotes).

With Gmail:

1. The Gmail account needs **2-Step Verification**. Then, in
   [myaccount.google.com/apppasswords](https://myaccount.google.com/apppasswords),
   create an **app password**. Supabase Auth's custom SMTP can use the same one.
2. In your local `.env` (Workers can't send SMTP), set:
   - `SMTP_HOST=smtp.gmail.com`
   - `SMTP_PORT=465`
   - `SMTP_USER=` the Gmail address
   - `SMTP_PASSWORD=` the app password
   - `SITE_URL=https://shop.xn--doagalleta-u9a.es`
3. Redeploy.

How it works:

- [`server/services/email.ts`](server/services/email.ts) is the only file that knows
  how emails are sent. Another provider means changing the `SMTP_*` variables, or
  that file.
- [`server/services/orderEmails.ts`](server/services/orderEmails.ts) has the texts.
  Everything the customer typed is escaped. A new order goes to the shop's contact
  email (or `SMTP_USER` if it's empty) and to every admin (from Supabase Auth), each
  address once. The customer's emails go to the email they gave in the order.
- The customer's replies go to the shop's contact email, and the admins' replies go
  to the customer.
- Gmail allows about 500 recipients a day, plenty for the shop.
- Without custom SMTP, **Supabase's own emails** (confirm account, recover password)
  only reach the project's team members, at 2 per hour. With Gmail as custom SMTP in
  Authentication → Emails → SMTP Settings, they reach everyone.

#### Promotional emails

They are written and sent by hand in Resend (*Broadcasts*). The shop keeps who accepted
them and copies it to Resend's contacts, sending only the email address
([`server/services/marketing.ts`](server/services/marketing.ts)).

Setup, once:

1. Run the migration `…19_marketing_consent.sql` **before** deploying: without it,
   `GET /api/me` fails.
2. Resend → *API Keys*: the key in `RESEND_API_KEY` needs **Full access**. A sending-only
   key can't manage contacts.
3. *Audience → Topics*: create "Novedades y ofertas" with default subscription
   **Opt-out** (it can't be changed later). Its ID is `RESEND_TOPIC_ID`.
4. *Audience → Segments*: create one for the customers who accept. Its ID is
   `RESEND_SEGMENT_ID`.
5. *Webhooks*: add `https://shop.xn--doagalleta-u9a.es/api/webhooks/resend` with the
   events `contact.updated`, `contact.topics.updated` and `email.complained`. Its signing
   secret is `RESEND_WEBHOOK_SECRET`.
6. Add the three variables to the Worker (*Settings → Variables and secrets*), the
   webhook's as a secret.

For each broadcast, choose the segment **and** the topic, and put the unsubscribe link
in the footer: `{{{RESEND_UNSUBSCRIBE_URL}}}`.

How it works:

- **Accepting**: only in the shop. Sign up and checkout ask a Yes/No question, with
  nothing selected beforehand and an answer required. At sign up, a "yes" is recorded
  once the email is confirmed. Checkout asks under the email, only to customers who
  haven't accepted yet; if the profile fails or takes over 2 seconds to load, it doesn't
  ask. *Mi perfil* has a checkbox.
- **The address** is always the account's. If the order has another email, checkout says
  so under the question.
- **Withdrawing**: in *Mi perfil*, with the link in the email or by marking an email as
  spam (order emails included). Order emails are still sent.
- **The accepted text** is stored as proof. It is in `marketing.ts` and in the app
  ([`marketing_consent.dart`](app/lib/widgets/marketing_consent.dart)): change both
  together, `npm test` fails if they differ.
  - Sign up and checkout: `QUESTION_CONSENT_TEXT`, which is `marketingQuestionText`, a
    space and `marketingYesText`.
  - *Mi perfil*: `CONSENT_TEXT`, the same as `marketingConsentText`. Also checkout in
    older versions of the app, which had a checkbox and don't send `marketing_prompt`.
- **Deleting the account** removes the contact from Resend. The history of consents is
  kept for 3 years as proof, as the privacy policy says.
- **Daily job**, at 04:17 UTC (`triggers` in `wrangler.jsonc`): retries what couldn't be
  sent to Resend, finishes removing deleted accounts and purges the history older than
  those 3 years. To stay within the 50 requests per run of Cloudflare's free plan, it
  handles up to 7 pending customers and 10 deleted accounts a day; the rest wait for the
  next day.

### 9. Search engines (SEO)

The shop is a Flutter app drawn on a canvas, so on its own every URL would be the
same empty page for Google and for link previews. The API fills in the public pages
instead ([`server/services/seo.ts`](server/services/seo.ts)):

- The Worker sends `/`, `/c/:slug` and `/product/:slug` to the API. It answers with
  the app page plus that page's title, description, canonical URL, Open Graph tags
  (photo and price in WhatsApp or Instagram previews; `og:image:alt` is the product's
  name, and pages without a photo share the 512×512 logo with its size) and
  schema.org data (product, price, breadcrumbs).
- The page's content (name, price, description, links) is in the HTML as text (the
  product description's bold, italic and underline as `<strong>`, `<em>` and `<u>`;
  in meta tags and schema.org it's plain text without marks). It
  shows while Flutter loads and is removed on Flutter's first frame.
- Products and categories that don't exist answer 404.
- `/robots.txt` keeps crawlers out of the admin, cart, checkout and account pages and
  points to `/sitemap.xml`, built from the catalog. Each URL has its last change date (`<lastmod>`): a product's own; a category's own or that of any product it shows (its sub-categories' too); the home page's, the newest of all, so Google knows what to read again. Preview deployments answer
  `Disallow: /`.
- The pages are cached by Cloudflare for 5 minutes, so catalog changes reach them
  within that time.
- `scripts/build-web.sh` publishes the app page as `app.html`, not `index.html`, so
  `/` reaches the Worker instead of a static file.
- `/preguntas-frecuentes` ([`server/services/faq.ts`](server/services/faq.ts)) answers
  the usual questions with FAQPage data: shipping area and cost (from the shop
  settings), delivery time, personalisation, payment, pickup, events, returns and
  damaged orders.
- `/nosotros` (*Sobre nosotras*, [`server/services/about.ts`](server/services/about.ts))
  tells the shop's story, how it works and the team, with AboutPage data (the shop's
  Store, founder and team). Its photos are static files in
  [`app/web/nosotros/`](app/web/nosotros/); only the exact `/nosotros` path runs the
  Worker (`run_worker_first` in `wrangler.jsonc`).
- `/privacidad` (the privacy policy, [`server/services/privacy.ts`](server/services/privacy.ts)).
  Its former static address `/privacidad.html`, which Google Play links to, and
  `/privacidad/` redirect (301) to it, keeping the query string; `run_worker_first`
  sends all three to the Worker. The contact email and phone come from
  the shop settings; with no email set it shows the shop's former address
  (`FALLBACK_CONTACT_EMAIL`), with no phone it leaves the phone line out. When the
  policy's wording changes, update the visible date (*Última actualización*) and
  `PRIVACY_UPDATED` together: it is the page's `dateModified` and its `<lastmod>` in
  the sitemap.
- None of these pages loads Flutter, but they all look like the app: `SITE_CSS` in `seo.ts` repeats
  its palette, page background (sage to sageLight with faint cross-stitches) and type
  scale, and `siteFooterHtml` its footer (wordmark, *Contacto*, *Información* and
  *Síguenos* with the Instagram and Facebook profiles). The app's own footer
  (`SiteFooter` in [`site_footer.dart`](app/lib/widgets/site_footer.dart), icons
  in [`social_icons.dart`](app/lib/widgets/social_icons.dart)) has the same columns;
  a change to the layout of one should be made in the other too.
- **The footer's links are one list for the whole site**:
  [`shared/site_links.json`](shared/site_links.json) has the *Información* links
  (label and path, in order) and the *Síguenos* profiles (name and URL). The server
  reads it directly ([`server/services/siteLinks.ts`](server/services/siteLinks.ts):
  `INFO_LINKS`, `SOCIAL_LINKS`, also used for schema.org `sameAs` and `llms.txt`); the
  app reads [`app/lib/core/site_links.g.dart`](app/lib/core/site_links.g.dart)
  (`siteInfoLinks`, `siteSocialLinks`), generated from it. After editing the JSON run
  `npm run gen:site-links` and commit both files; `npm test` fails while the Dart
  file is out of date. The *Cookies* entry (`"action": "cookies"`) reopens the cookie
  banner: in the app it's a button, on the standalone pages a link to `/?cookies`,
  which opens the shop with the banner shown. A new social network also needs its
  icon (`SOCIAL_ICONS` in `seo.ts` and `social_icons.dart`).
- Products carry shipping and return data, kept in sync with the FAQ answers:
  standard shipping to the peninsula with the delivery time (3–7 working days to make,
  1–2 days in transit), `doesNotShip` for Baleares, Canarias, Ceuta and Melilla
  (postal code prefixes 07, 35, 38, 51, 52: on request), and a return policy
  (personalised products: no returns; the rest: 7 days by mail, return shipping
  paid by the customer).
- `/llms.txt` describes the shop for AI assistants.

After deploying, add the site in
[Google Search Console](https://search.google.com/search-console) and submit
`https://shop.xn--doagalleta-u9a.es/sitemap.xml`.

#### Google Merchant Center (Shopping)

`npm run merchant-feed` writes the product file for
[Merchant Center](https://merchants.google.com) to
`exports/google-merchant-<date>.tsv` (git-ignored; pass another path after `--`).
It reads the active products, categories and shipping settings from Supabase with
the `.env` keys (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`,
`SITE_URL`), and lists what Google may flag (no photo, no category, options with
different prices).

- One item per product (`id` = the product's id), at its lowest price, with the Google
  title when set, plain-text description, photos, availability, the category path as
  `product_type`, `identifier_exists: no` (handmade, no barcode) and standard shipping
  to Spain (free from the free-shipping threshold). The format is built in
  [`merchantFeed.ts`](server/services/merchantFeed.ts).
- Upload it in Merchant Center → *Products* → *Add product source* → *Add products
  from a file* → *Upload a file from your computer*, with the language set to
  **Spanish**. It doesn't update by itself: run it again and re-upload after changing
  prices or products.

## Administrators

The role lives in `dona_galleta.profiles.role` (`customer` or `admin`) and nobody can change
it from the app: run these in Supabase's SQL editor. The person must have signed in
at least once, since that's when their profile row is created; otherwise the update
changes 0 rows.

**Make someone admin:**

```sql
update dona_galleta.profiles
set role = 'admin', updated_at = now()
where id = (select id from auth.users where lower(email) = lower('someone@example.com'));
```

**Remove the role:**

```sql
update dona_galleta.profiles
set role = 'customer', updated_at = now()
where id = (select id from auth.users where lower(email) = lower('someone@example.com'));
```

**List admins:**

```sql
select u.email, p.full_name, p.updated_at
from dona_galleta.profiles p
join auth.users u on u.id = p.id
where p.role = 'admin'
order by u.email;
```

The API checks the role on every `/api/admin/*` request, so a change applies right
away. The app shows or hides "Administración" in the account menu after reloading
the page or signing in again.

## API

All bodies are JSON in snake_case. Authenticated routes need
`Authorization: Bearer <access token>` (from `/api/auth/login`); `/api/admin/*` also
needs the admin role.

| Method | Path | Description |
| --- | --- | --- |
| GET | `/api/health` | Health check. |
| POST | `/api/auth/signup` | `{email, password, full_name?, marketing_opt_in?, redirect_to?}` → `{session, confirmation_required}` (`session` is null until the email is confirmed). |
| POST | `/api/auth/login` | `{email, password}` → session `{access_token, refresh_token, expires_at, user}`. |
| POST | `/api/auth/refresh` | `{refresh_token}` → new session (each refresh token works once). |
| POST | `/api/auth/logout` | Ends the caller's session (its refresh token stops working). |
| POST | `/api/auth/recover` | `{email, redirect_to?}`: emails a link to choose a new password. Same answer for unknown emails. |
| PUT | `/api/auth/password` | `{password, current_password?}` → new session. `current_password` is required unless the session comes from a recovery link. |
| GET | `/api/categories` | Active categories, in menu order. No session needed. |
| GET | `/api/products?featured=true`, `?category=<slug>`, `?q=<text>`, `&sort=price\|price_desc\|name` | Active products with variants and images; a category includes its sub-categories (404 if it doesn't exist). Cheapest first by default (lowest active variant price, as shown on the cards); `name` is alphabetical in Spanish. |
| GET | `/api/products/:slug` | One active product (404 if not found or inactive). |
| GET | `/api/settings` | Shipping and contact settings. |
| GET / PATCH / DELETE | `/api/me` | Current profile (created on first call) / update `{full_name, phone, birth_date, marketing_opt_in}` / delete the account with `{password}`. The email can't be changed. Deleting keeps the orders (without `user_id`) and is refused for admins. |
| GET | `/api/cart` | Cart with nested products and totals. |
| POST | `/api/cart/items` | Add `{variant_id, quantity, customization, choices}`. `choices` is the value picked in each choice list, by list name. |
| PATCH / DELETE | `/api/cart/items/:id` | Set `{quantity}` (0 removes) / remove. |
| POST | `/api/checkout` | Place an order from the cart; `coupon_code` is optional, and so is `marketing_opt_in` (`true` accepts promotional emails; `false` changes nothing). `marketing_prompt` (`question` or `checkbox`, the default) says how the app asked, to store the accepted text. |
| POST | `/api/checkout/coupon` | `{code}` → `{code, description, discount_type, amount_cents, percent}` if the customer can use it today, or 409 with a `code` saying why not (`coupon_not_found`, `coupon_inactive`, `coupon_not_started`, `coupon_expired`, `coupon_already_used`). |
| GET | `/api/orders`, `/api/orders/:id` | Own orders (admins can open any order). |
| POST | `/api/orders/:id/cancel` | Cancel an order that is still received and not paid (admins: any order). |
| GET | `/api/admin/orders?status=&paid=` | All orders; `status` takes one or several (`delivered,cancelled`), `paid` is `true` or `false`. |
| GET | `/api/admin/orders/summary?period=month\|quarter\|year\|all` | Figures for the *Resumen* page. |
| GET | `/api/admin/orders/export?month=2026-11` | That month's orders (Spain's calendar) as a CSV file for Excel in Spanish: one row per order, with the columns chosen in *Columnas del Excel* (every column if none), including what each order cost (units at product cost, units at a variant's own cost, suppliers' transport, boxes, total cost) and the profit (total minus total cost, negative on a loss), `;` between columns, decimal commas, UTF-8 with BOM. Text a customer typed that starts with `=`, `+`, `-` or `@` gets a leading `'` so Excel doesn't treat it as a formula; a plain negative amount doesn't. |
| GET | `/api/admin/orders/export-columns` | Every column the monthly file can have (`available`: key and label, default order) and the chosen ones in order (`selected`). |
| PUT | `/api/admin/orders/export-columns` | `{ "columns": ["order_number", "total", …] }`: the file's columns in order (at least one, no repeats). The default list is saved as `NULL`, so columns added later show up. |
| GET | `/api/admin/orders/:id/costs` | What the order cost: each article (`unit_cost_cents`, box, `line_cost_cents`), each supplier's transport once, `total_cost_cents`, and whether some article has no cost (`missing_costs`) or was worked out with today's costs (`estimated`). |
| PATCH | `/api/admin/orders/:id` | `{status?, paid?, admin_notes?}`. |
| POST | `/api/webhooks/resend` | Resend's unsubscribes and spam complaints. No session: the signature is checked (401 if it's wrong). |
| POST | `/api/devices` | Register an app install for push notifications: `{fid, platform: "android"}`. With a session it is linked to that user, without one to nobody. |
| POST | `/api/admin/devices` | The same, for older app builds (admins only). |
| GET / POST | `/api/admin/categories` | All categories (including inactive, with `product_count`) / create `{name, slug, parent_id, description, is_active}`. |
| PUT / PATCH / DELETE | `/api/admin/categories/:id` | Replace / toggle `{is_active}` / delete (only if it has no products or sub-categories). |
| POST | `/api/admin/categories/:id/move` | `{direction: "up" \| "down"}` among its siblings. |
| GET / POST | `/api/admin/products` | List all / create with `variants` and `category_ids` (the first is the main category). Admin reads and writes also carry `cost_cents`, `supplier_id` and `box_size`, and `cost_cents` on each variant (never the store's product endpoints). |
| GET / PUT / PATCH / DELETE | `/api/admin/products/:id` | Read / replace with variants / toggle `is_active`, `is_featured` / delete. |
| POST | `/api/admin/products/:id/duplicate` | Copy the product: hidden, not featured, "(copia)" in the name, a free slug (`-copia`, `-copia-2`...), variants without SKU, same categories, and its own copy of each stored photo. Returns the copy (201). |
| POST | `/api/admin/products/:id/images/upload-url` | `{file_name}` → `{bucket, path, token, content_type}`: a one-time signed upload for the Supabase SDK. |
| POST | `/api/admin/products/:id/images` | Register `{storage_path}` or `{url}`. |
| DELETE | `/api/admin/images/:id` | Delete an image (and its file). |
| PUT | `/api/admin/settings` | Update shipping and contact settings. |
| GET / PUT | `/api/admin/cost-settings` | Box prices: `{ "box_s_cents", "box_m_cents", "box_l_cents" }`. |
| GET / POST | `/api/admin/suppliers` | List suppliers (with how many products use each) / add one: `{ "name", "transport_cents" }`. A repeated name is a 409 with `code: supplier_name_taken`. |
| PUT / DELETE | `/api/admin/suppliers/:id` | Update or delete a supplier. Its products are left without one; past orders keep its name. |
| GET / POST | `/api/admin/coupons` | Every coupon with its `status` today (`active`, `scheduled`, `expired`, `disabled`) and `uses` (orders not cancelled) / create `{code, description, starts_on, ends_on, usage: once_per_user\|once_per_order, discount_type: amount\|percent\|free_shipping, amount_cents?, percent?, is_active}`. A repeated code is refused (409, `coupon_code_taken`). |
| PUT / PATCH | `/api/admin/coupons/:id` | Replace / toggle `{is_active}`. Coupons aren't deleted: switch them off. |

Errors come back as `{"error": "..."}` with 400 (invalid input), 401, 403, 404,
409 (business rule, e.g. out of stock) or 429 (too many attempts). Authentication
and coupon errors also carry a `code` (`invalid_credentials`, `email_not_confirmed`,
`wrong_password`, `over_request_rate_limit`...) that the app turns into a message
in Spanish.

## Development

```bash
npm run typecheck && npm test                  # API
npm run gen:site-links                         # after editing shared/site_links.json
cd app && flutter analyze && flutter test      # Flutter
```

New forms in the app: call `validateForm`
([`form_validation.dart`](app/lib/widgets/form_validation.dart)) instead of
`validate()`, so the first field with an error scrolls into view and gets the focus,
and send with a `SubmitButton` ([`common.dart`](app/lib/widgets/common.dart)), which
keeps the keyboard focus while sending. Error text uses `AppColors.error`.
