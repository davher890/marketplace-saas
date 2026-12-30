import { isAdmin, optionalUser, requireAdmin, requireUser } from './auth';
import { corsHeaders, readBody, Reply } from './http';
import { Router } from './router';
import * as cart from './services/cart';
import * as catalog from './services/catalog';
import * as costs from './services/costs';
import * as coupons from './services/coupons';
import * as categories from './services/categories';
import * as marketing from './services/marketing';
import * as orderEmails from './services/orderEmails';
import * as orderExport from './services/orderExport';
import * as orderSummary from './services/orderSummary';
import * as orders from './services/orders';
import * as products from './services/products';
import * as profiles from './services/profiles';
import * as push from './services/push';
import * as seo from './services/seo';
import * as sessions from './services/sessions';
import * as settings from './services/settings';
import { supabaseAdmin } from './supabase';

/**
 * Every API endpoint. Request and response bodies use snake_case, matching the
 * database columns (and the Flutter models).
 */
export const router = new Router()
  // --- Public ---------------------------------------------------------------
  .get('/api/health', async () => ({
    status: 'ok',
    configured: {
      supabase_url: Boolean(process.env.SUPABASE_URL),
      publishable_key: Boolean(process.env.SUPABASE_PUBLISHABLE_KEY),
      secret_key: Boolean(process.env.SUPABASE_SECRET_KEY),
    },
  }))
  // Storefront catalog: no session needed.
  .get('/api/categories', async () => catalog.listCategories())
  .get('/api/products', async ({ query }) =>
    catalog.listProducts({
      category: query.get('category'),
      featured: query.get('featured') === 'true',
      search: query.get('q')?.slice(0, 100),
      sort: catalog.parseSort(query.get('sort')),
    }),
  )
  .get('/api/products/:slug', async ({ params }) => catalog.getProductBySlug(params.slug))
  .get('/api/settings', async () => settings.getSettings())

  // --- Shop pages for search engines (see services/seo.ts) -----------------
  // The Worker (worker/index.ts → apiPath) sends the shop's page URLs here.
  .get('/api/seo/home', async ({ request }) => seo.pageResponse(request, '/', seo.loadHome))
  .get('/api/seo/c/:slug', async ({ request, params }) =>
    seo.pageResponse(request, `/c/${params.slug}`, seo.loadCategory(params.slug)),
  )
  .get('/api/seo/product/:slug', async ({ request, params }) =>
    seo.pageResponse(request, `/product/${params.slug}`, seo.loadProduct(params.slug)),
  )
  // Addresses neither the app nor the API knows (see worker/index.ts).
  .get('/api/seo/not-found', async ({ request }) =>
    seo.pageResponse(request, new URL(request.url).searchParams.get('path') ?? '/', seo.loadNotFound),
  )
  .get('/api/seo/faq', async ({ request }) => seo.faqResponse(request))
  .get('/api/seo/about', async ({ request }) => seo.aboutResponse(request))
  .get('/api/seo/privacy', async ({ request }) => seo.privacyResponse(request))
  .get('/api/seo/llms.txt', async ({ request }) => seo.llmsResponse(request))
  .get('/api/seo/robots.txt', async ({ request }) => seo.robotsResponse(request))
  .get('/api/seo/sitemap.xml', async ({ request }) => seo.sitemapResponse(request))

  // --- Authentication (the app never calls Supabase Auth directly) ----------
  .post('/api/auth/signup', async ({ request }) =>
    new Reply(await sessions.signUp(await readBody(request, sessions.signUpSchema)), 201),
  )
  .post('/api/auth/login', async ({ request }) =>
    sessions.signIn(await readBody(request, sessions.signInSchema)),
  )
  .post('/api/auth/refresh', async ({ request }) =>
    sessions.refresh(await readBody(request, sessions.refreshSchema)),
  )
  .post('/api/auth/logout', async ({ request }) => sessions.signOut((await requireUser(request)).accessToken))
  .post('/api/auth/recover', async ({ request }) =>
    sessions.recover(await readBody(request, sessions.recoverSchema)),
  )
  .put('/api/auth/password', async ({ request }) => {
    const user = await requireUser(request);
    return sessions.changePassword(user, user.accessToken, await readBody(request, sessions.changePasswordSchema));
  })

  // --- Current user ---------------------------------------------------------
  .get('/api/me', async ({ request }) => profiles.getOrCreateProfile(await requireUser(request)))
  .patch('/api/me', async ({ request }) => {
    const user = await requireUser(request);
    return profiles.updateProfile(user, await readBody(request, profiles.updateProfileSchema));
  })
  .delete('/api/me', async ({ request }) => {
    const user = await requireUser(request);
    return profiles.deleteAccount(user, await readBody(request, profiles.deleteAccountSchema));
  })

  // --- Cart -------------------------------------------------------------------
  .get('/api/cart', async ({ request }) => cart.getCart(await requireUser(request)))
  .post('/api/cart/items', async ({ request }) => {
    const user = await requireUser(request);
    return cart.addItem(user, await readBody(request, cart.addItemSchema));
  })
  .patch('/api/cart/items/:id', async ({ request, params }) => {
    const user = await requireUser(request);
    const { quantity } = await readBody(request, cart.updateItemSchema);
    return cart.updateItem(user, params.id, quantity);
  })
  .delete('/api/cart/items/:id', async ({ request, params }) =>
    cart.removeItem(await requireUser(request), params.id),
  )

  // --- Checkout and customer orders -----------------------------------------
  .post('/api/checkout', async ({ request }) => {
    const user = await requireUser(request);
    const input = await readBody(request, orders.checkoutSchema);
    const order = await orders.placeOrder(user, input);
    // Awaited so the work isn't cut off once the response is sent. They
    // never throw, so a failed notification or email doesn't fail the checkout.
    await Promise.all([
      push.notifyAdminsOfOrder(order),
      orderEmails.sendNewOrderEmails(order),
      input.marketing_opt_in ? marketing.grantFromCheckout(user, input.marketing_prompt) : null,
    ]);
    return new Reply({ order }, 201);
  })
  // The customer applies a discount code: is it usable, and what does it give?
  // The discount itself is worked out again when the order is placed.
  .post('/api/checkout/coupon', async ({ request }) => {
    const user = await requireUser(request);
    const { code } = await readBody(request, coupons.applyCouponSchema);
    return coupons.publicCoupon(await coupons.usableCoupon(user, code));
  })
  .get('/api/orders', async ({ request }) => {
    const user = await requireUser(request);
    return orders.listOrders(user.db, { userId: user.id });
  })
  .get('/api/orders/:id', async ({ request, params }) => {
    const user = await requireUser(request);
    return orders.getOrderFor(user, params.id, await isAdmin(user));
  })
  .post('/api/orders/:id/cancel', async ({ request, params }) => {
    const user = await requireUser(request);
    return orders.cancelOrder(user, params.id, await isAdmin(user));
  })

  // --- Webhooks (no session: the signature is checked instead) ---------------
  // Resend: unsubscribes and spam complaints from promotional emails.
  .post('/api/webhooks/resend', async ({ request }) =>
    marketing.handleResendWebhook(request.headers, await request.text()),
  )

  // --- Push notification devices (any app install, signed in or not) --------
  .post('/api/devices', async ({ request }) => {
    const user = await optionalUser(request);
    return push.registerDevice(user, await readBody(request, push.registerDeviceSchema));
  })
  // Older app builds register here (admins only).
  .post('/api/admin/devices', async ({ request }) => {
    const user = await requireAdmin(request);
    return push.registerDevice(user, await readBody(request, push.registerDeviceSchema));
  })

  // --- Admin: orders --------------------------------------------------------
  .get('/api/admin/orders', async ({ request, query }) => {
    await requireAdmin(request);
    return orders.listOrders(supabaseAdmin(), {
      statuses: orders.parseStatuses(query.get('status')),
      paid: orders.parsePaid(query.get('paid')),
    });
  })
  // Counts per status, sales per month and best sellers for the "Resumen" page.
  .get('/api/admin/orders/summary', async ({ request, query }) => {
    await requireAdmin(request);
    return orderSummary.getOrderSummary(orderSummary.parsePeriod(query.get('period')));
  })
  // A month's orders as a CSV file (Excel in Spanish), from the "Resumen" page.
  .get('/api/admin/orders/export', async ({ request, query }) => {
    await requireAdmin(request);
    return orderExport.monthOrdersCsvResponse(orderExport.parseMonth(query.get('month')), corsHeaders(request));
  })
  // Which columns the monthly file has, and in what order ("Columnas del Excel").
  .get('/api/admin/orders/export-columns', async ({ request }) => {
    await requireAdmin(request);
    return orderExport.exportColumnsSetting();
  })
  .put('/api/admin/orders/export-columns', async ({ request }) => {
    await requireAdmin(request);
    const { columns } = await readBody(request, orderExport.exportColumnsSchema);
    return orderExport.saveExportColumns(columns);
  })
  // What an order cost the shop: each article, its box and the suppliers' transport.
  .get('/api/admin/orders/:id/costs', async ({ request, params }) => {
    await requireAdmin(request);
    return costs.getOrderCosts(params.id);
  })
  .patch('/api/admin/orders/:id', async ({ request, params }) => {
    const admin = await requireAdmin(request);
    return orders.adminUpdateOrder(admin, params.id, await readBody(request, orders.adminUpdateOrderSchema));
  })

  // --- Admin: catalog -------------------------------------------------------
  .get('/api/admin/categories', async ({ request }) => {
    await requireAdmin(request);
    return categories.listCategories();
  })
  .post('/api/admin/categories', async ({ request }) => {
    await requireAdmin(request);
    const category = await categories.createCategory(await readBody(request, categories.categorySchema));
    return new Reply(category, 201);
  })
  .put('/api/admin/categories/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return categories.updateCategory(params.id, await readBody(request, categories.categorySchema));
  })
  .patch('/api/admin/categories/:id', async ({ request, params }) => {
    await requireAdmin(request);
    const { is_active } = await readBody(request, categories.patchCategorySchema);
    return categories.setCategoryActive(params.id, is_active);
  })
  .post('/api/admin/categories/:id/move', async ({ request, params }) => {
    await requireAdmin(request);
    const { direction } = await readBody(request, categories.moveCategorySchema);
    return categories.moveCategory(params.id, direction);
  })
  .delete('/api/admin/categories/:id', async ({ request, params }) => {
    await requireAdmin(request);
    await categories.deleteCategory(params.id);
    return new Reply(null, 204);
  })
  .get('/api/admin/products', async ({ request }) => {
    await requireAdmin(request);
    return products.listProducts();
  })
  .post('/api/admin/products', async ({ request }) => {
    await requireAdmin(request);
    const product = await products.saveProduct(null, await readBody(request, products.productSchema));
    return new Reply(product, 201);
  })
  .get('/api/admin/products/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return products.getProduct(params.id);
  })
  .put('/api/admin/products/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return products.saveProduct(params.id, await readBody(request, products.productSchema));
  })
  .patch('/api/admin/products/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return products.patchProduct(params.id, await readBody(request, products.patchProductSchema));
  })
  .delete('/api/admin/products/:id', async ({ request, params }) => {
    await requireAdmin(request);
    await products.deleteProduct(params.id);
    return new Reply(null, 204);
  })
  .post('/api/admin/products/:id/duplicate', async ({ request, params }) => {
    await requireAdmin(request);
    return new Reply(await products.duplicateProduct(params.id), 201);
  })
  .post('/api/admin/products/:id/images/upload-url', async ({ request, params }) => {
    await requireAdmin(request);
    const { file_name } = await readBody(request, products.uploadUrlSchema);
    return products.createImageUpload(params.id, file_name);
  })
  .post('/api/admin/products/:id/images', async ({ request, params }) => {
    await requireAdmin(request);
    const product = await products.addImage(params.id, await readBody(request, products.addImageSchema));
    return new Reply(product, 201);
  })
  .delete('/api/admin/images/:id', async ({ request, params }) => {
    await requireAdmin(request);
    await products.deleteImage(params.id);
    return new Reply(null, 204);
  })

  // --- Admin: coupons -------------------------------------------------------
  .get('/api/admin/coupons', async ({ request }) => {
    await requireAdmin(request);
    return coupons.listCoupons();
  })
  .post('/api/admin/coupons', async ({ request }) => {
    await requireAdmin(request);
    return new Reply(await coupons.createCoupon(await readBody(request, coupons.couponSchema)), 201);
  })
  .put('/api/admin/coupons/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return coupons.updateCoupon(params.id, await readBody(request, coupons.couponSchema));
  })
  .patch('/api/admin/coupons/:id', async ({ request, params }) => {
    await requireAdmin(request);
    const { is_active } = await readBody(request, coupons.patchCouponSchema);
    return coupons.setCouponActive(params.id, is_active);
  })

  // --- Admin: costs (box prices and suppliers, in Ajustes) -------------------
  .get('/api/admin/cost-settings', async ({ request }) => {
    await requireAdmin(request);
    return costs.getCostSettings();
  })
  .put('/api/admin/cost-settings', async ({ request }) => {
    await requireAdmin(request);
    return costs.saveCostSettings(await readBody(request, costs.costSettingsSchema));
  })
  .get('/api/admin/suppliers', async ({ request }) => {
    await requireAdmin(request);
    return costs.listSuppliers();
  })
  .post('/api/admin/suppliers', async ({ request }) => {
    await requireAdmin(request);
    return new Reply(await costs.createSupplier(await readBody(request, costs.supplierSchema)), 201);
  })
  .put('/api/admin/suppliers/:id', async ({ request, params }) => {
    await requireAdmin(request);
    return costs.updateSupplier(params.id, await readBody(request, costs.supplierSchema));
  })
  .delete('/api/admin/suppliers/:id', async ({ request, params }) => {
    await requireAdmin(request);
    await costs.deleteSupplier(params.id);
    return new Reply(null, 204);
  })

  // --- Admin: settings ------------------------------------------------------
  .put('/api/admin/settings', async ({ request }) => {
    await requireAdmin(request);
    return settings.updateSettings(await readBody(request, settings.settingsSchema));
  });
