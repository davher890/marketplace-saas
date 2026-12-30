import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { beforeEach, mock, test } from 'node:test';

import worker from '../../worker/index';
import { handle } from '../handler';
import { CONSENT_TEXT, QUESTION_CONSENT_TEXT, runDailyJob, validSignature } from './marketing';

// The real API against fake Supabase and Resend servers (fetch is replaced:
// nothing leaves this process).

const USER = '7b1f3c52-0d5e-4c1a-9f57-2a4f7f0f6a11';
const EMAIL = 'ana@example.com';
const TOPIC = 'topic-1';
const SECRET = `whsec_${Buffer.from('a test secret').toString('base64')}`;

type Row = Record<string, any>;
interface Call {
  method: string;
  path: string;
  body: any;
  headers: Headers;
}

let tables: Record<string, Row[]>;
let users: Record<string, { id: string; email: string; user_metadata: Row }>;
let contacts: Map<string, { unsubscribed: boolean; topic: string | null; segments: string[] }>;
let resendCalls: Call[];
let signups: Row[];
/** Return a response to replace the fake server's; undefined to carry on. */
let intercept: (call: Call & { host: string }) => Response | undefined | void;

const reply = (body: unknown, status = 200) => new Response(status === 204 ? null : JSON.stringify(body), { status });

/** The few PostgREST filters the API uses. */
function matches(row: Row, params: URLSearchParams): boolean {
  const asText = (value: unknown) => (value === null || value === undefined ? 'null' : String(value));
  const compare = (value: unknown, other: string) => {
    if (value === null || value === undefined) return NaN;
    return new Date(String(value)).getTime() - new Date(other).getTime();
  };
  return [...params].every(([column, filter]) => {
    if (['select', 'order', 'limit', 'on_conflict', 'columns'].includes(column)) return true;
    const [, op, value] = /^(not\.is|eq|is|in|lt|lte)\.(.*)$/.exec(filter) ?? assert.fail(`filter ${column}=${filter}`);
    const cell = row[column];
    if (op === 'eq') return cell !== null && asText(cell) === value;
    if (op === 'is') return asText(cell) === value;
    if (op === 'not.is') return asText(cell) !== value;
    if (op === 'in') return value.slice(1, -1).split(',').map((v) => v.replace(/^"|"$/g, '')).includes(asText(cell));
    return op === 'lt' ? compare(cell, value) < 0 : compare(cell, value) <= 0;
  });
}

function postgrest(table: string, params: URLSearchParams, call: Call): Response {
  const rows = (tables[table] ??= []);
  const single = call.headers.get('accept')?.includes('vnd.pgrst.object');
  const answer = (found: Row[]) => {
    if (!single) return reply(found);
    return found.length === 1 ? reply(found[0]) : reply({ code: 'PGRST116', message: 'no rows', details: `The result contains ${found.length} rows` }, 406);
  };
  if (call.method === 'POST') {
    const added = (Array.isArray(call.body) ? call.body : [call.body]) as Row[];
    const result = added.filter((row) => !(params.has('on_conflict') && rows.some((r) => r.id === row.id)));
    for (const row of result) {
      if (table === 'profiles') Object.assign(row, { role: 'customer', marketing_opt_in: false, marketing_opt_in_at: null, marketing_sync_pending: false, ...row });
      else row.id = Math.max(0, ...rows.map((r) => r.id)) + 1;
      rows.push(row);
    }
    return answer(result);
  }
  let found = rows.filter((row) => matches(row, params));
  if (call.method === 'PATCH') {
    if (table === 'marketing_consent_events') assert.deepEqual(Object.keys(call.body), ['account_deleted_at']);
    found.forEach((row) => Object.assign(row, call.body));
  }
  if (call.method === 'DELETE') tables[table] = rows.filter((row) => !found.includes(row));
  if (call.method === 'GET') {
    found = [...found];
    if (params.get('order') === 'id.desc') found.sort((a, b) => b.id - a.id);
    if (params.has('limit')) found = found.slice(0, Number(params.get('limit')));
  }
  return answer(found);
}

function resendServer(call: Call): Response {
  const [, , id, sub, segment] = call.path.split('/').map(decodeURIComponent);
  if (!call.path.startsWith('/contacts')) return reply({ id: 'email' });
  if (call.method === 'POST' && !id) {
    contacts.set(call.body.email, {
      unsubscribed: call.body.unsubscribed,
      topic: call.body.topics[0].subscription,
      segments: (call.body.segments ?? []).map((s: Row) => s.id),
    });
    return reply({ id: 'c1' }, 201);
  }
  const contact = contacts.get(id);
  if (!contact) return reply({ name: 'not_found' }, 404);
  if (call.method === 'DELETE') contacts.delete(id);
  else if (sub === 'topics') {
    assert.ok(Array.isArray(call.body), 'the topics body is a bare list');
    contact.topic = call.body[0].subscription;
  } else if (sub === 'segments') contact.segments.push(segment);
  else contact.unsubscribed = call.body.unsubscribed;
  return reply({ id: 'c1' });
}

mock.method(globalThis, 'fetch', async (input: string | URL | Request, init: RequestInit = {}) => {
  const url = new URL(input instanceof Request ? input.url : input);
  const text = typeof init.body === 'string' ? init.body : null;
  const call: Call = {
    method: init.method ?? 'GET',
    path: url.pathname,
    body: text ? JSON.parse(text) : undefined,
    headers: new Headers(init.headers),
  };
  if (url.host === 'api.resend.com') resendCalls.push(call);
  const replaced = intercept({ ...call, host: url.host });
  if (replaced) return replaced;
  if (url.host === 'api.resend.com') return resendServer(call);
  assert.equal(url.host, 'supabase.test');
  if (url.pathname.startsWith('/rest/v1/')) return postgrest(url.pathname.slice('/rest/v1/'.length), url.searchParams, call);
  if (url.pathname === '/auth/v1/user') return reply(users[USER]);
  if (url.pathname === '/auth/v1/signup') {
    signups.push(call.body);
    return reply({ id: USER, email: call.body.email });
  }
  if (url.pathname === '/auth/v1/token') return reply({ access_token: 'x.y.z', refresh_token: 'r', expires_in: 3600, token_type: 'bearer', user: users[USER] });
  if (url.pathname === '/auth/v1/logout') return reply({}, 204);
  const id = url.pathname.replace('/auth/v1/admin/users/', '');
  if (call.method === 'DELETE') {
    delete users[id];
    tables.profiles = tables.profiles.filter((row) => row.id !== id);
    events().forEach((event) => event.user_id === id && (event.user_id = null));
    return reply({});
  }
  return users[id] ? reply(users[id]) : reply({ code: 'user_not_found', message: 'User not found' }, 404);
});
const errors = mock.method(console, 'error', () => {});

const profile = () => tables.profiles.find((row) => row.id === USER)!;
const events = () => tables.marketing_consent_events;
const history = () => events().map((event) => `${event.granted ? '+' : '-'}${event.source}`);
const daysAgo = (days: number) => new Date(Date.now() - days * 86_400_000).toISOString();

function addEvent(event: Row): void {
  events().push({ id: events().length + 1, user_id: USER, email: EMAIL, granted: true, source: 'profile', consent_text: CONSENT_TEXT, created_at: daysAgo(10), account_deleted_at: null, ...event });
}

/** Ana accepted 10 days ago and Resend knows. */
function optedIn(): void {
  Object.assign(profile(), { marketing_opt_in: true, marketing_opt_in_at: daysAgo(10) });
  addEvent({ created_at: profile().marketing_opt_in_at });
  contacts.set(EMAIL, { unsubscribed: false, topic: 'opt_in', segments: [] });
}

beforeEach(() => {
  Object.assign(process.env, {
    SUPABASE_URL: 'https://supabase.test',
    SUPABASE_PUBLISHABLE_KEY: 'public',
    SUPABASE_SECRET_KEY: 'secret',
    RESEND_API_KEY: 're_test',
    RESEND_TOPIC_ID: TOPIC,
    RESEND_WEBHOOK_SECRET: SECRET,
  });
  delete process.env.RESEND_SEGMENT_ID;
  delete process.env.EMAIL_FROM;
  delete process.env.FIREBASE_SERVICE_ACCOUNT;
  tables = {
    profiles: [{ id: USER, full_name: 'Ana', role: 'customer', marketing_opt_in: false, marketing_opt_in_at: null, marketing_sync_pending: false }],
    marketing_consent_events: [],
  };
  users = { [USER]: { id: USER, email: EMAIL, user_metadata: {} } };
  contacts = new Map();
  resendCalls = [];
  signups = [];
  intercept = () => {};
  errors.mock.resetCalls();
});

async function api(method: string, path: string, body?: unknown): Promise<{ status: number; body: any }> {
  const response = await handle(
    new Request(`https://shop.test${path}`, {
      method,
      headers: { Authorization: 'Bearer token' },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
  );
  return { status: response.status, body: await response.json() };
}

async function webhook(event: unknown, options: { secret?: string; at?: number } = {}): Promise<number> {
  const body = JSON.stringify(event);
  const timestamp = String(Math.floor((options.at ?? Date.now()) / 1000));
  const key = Buffer.from((options.secret ?? SECRET).slice('whsec_'.length), 'base64');
  const signature = createHmac('sha256', key).update(`msg_1.${timestamp}.${body}`).digest('base64');
  const response = await handle(
    new Request('https://shop.test/api/webhooks/resend', {
      method: 'POST',
      headers: { 'svix-id': 'msg_1', 'svix-timestamp': timestamp, 'svix-signature': `v1,${signature}` },
      body,
    }),
  );
  return response.status;
}

const unsubscribed = (at = new Date().toISOString(), email = EMAIL) => ({ type: 'contact.updated', created_at: at, data: { email, unsubscribed: true } });

// --- Mi perfil ---------------------------------------------------------------

test('PATCH /api/me accepts: proof, state and a new contact with only the email', async () => {
  const { status, body } = await api('PATCH', '/api/me', { marketing_opt_in: true });
  assert.equal(status, 200);
  assert.equal(body.marketing_opt_in, true);
  assert.equal('marketing_opt_in_at' in body, false);
  assert.equal(events().length, 1);
  assert.equal(events()[0].email, EMAIL);
  assert.equal(events()[0].source, 'profile');
  assert.equal(events()[0].consent_text, 'Quiero recibir novedades y ofertas de Doña Galleta por email. Puedo darme de baja cuando quiera.');
  assert.equal(events()[0].created_at, profile().marketing_opt_in_at);
  assert.equal(profile().marketing_sync_pending, false);
  const created = resendCalls.at(-1)!;
  assert.deepEqual(created.body, { email: EMAIL, unsubscribed: false, topics: [{ id: TOPIC, subscription: 'opt_in' }] });
  assert.ok(resendCalls.every((call) => call.headers.get('user-agent')));
});

test('PATCH /api/me with the same value, or without it, changes nothing', async () => {
  await api('PATCH', '/api/me', { marketing_opt_in: false });
  await api('PATCH', '/api/me', { full_name: 'Ana' });
  assert.equal(events().length, 0);
  optedIn();
  await api('PATCH', '/api/me', { marketing_opt_in: true });
  assert.equal(events().length, 1);
  assert.equal(resendCalls.length, 0);
});

test('withdrawing unsubscribes the contact from everything; accepting again brings it back', async () => {
  optedIn();
  const { body } = await api('PATCH', '/api/me', { marketing_opt_in: false });
  assert.equal(body.marketing_opt_in, false);
  assert.deepEqual(history(), ['+profile', '-profile']);
  assert.equal(events()[1].consent_text, null);
  assert.deepEqual(contacts.get(EMAIL), { unsubscribed: true, topic: 'opt_out', segments: [] });

  process.env.RESEND_SEGMENT_ID = 'seg-1';
  await api('PATCH', '/api/me', { marketing_opt_in: true });
  assert.deepEqual(contacts.get(EMAIL), { unsubscribed: false, topic: 'opt_in', segments: ['seg-1'] });
  assert.equal(profile().marketing_sync_pending, false);
});

test('Resend failing (or not configured) is not an error, and stays pending', async () => {
  intercept = ({ host }) => (host === 'api.resend.com' ? reply({ name: 'rate_limit_exceeded', message: EMAIL }, 429) : undefined);
  assert.equal((await api('PATCH', '/api/me', { marketing_opt_in: true })).status, 200);
  assert.equal(profile().marketing_opt_in, true);
  assert.equal(profile().marketing_sync_pending, true);
  assert.doesNotMatch(errors.mock.calls.map((call) => call.arguments.map(String).join(' ')).join('\n'), /ana@/);

  delete process.env.RESEND_TOPIC_ID;
  resendCalls = [];
  await api('PATCH', '/api/me', { marketing_opt_in: false });
  assert.equal(resendCalls.length, 0);
  assert.equal(profile().marketing_sync_pending, true);
});

test('a database failure is an error in Mi perfil; a missing withdrawal record is added on retry', async () => {
  const failInsert = ({ method, path }: Call) => (method === 'POST' && path.endsWith('/marketing_consent_events') ? reply({ message: 'down' }, 500) : undefined);
  intercept = failInsert;
  assert.equal((await api('PATCH', '/api/me', { marketing_opt_in: true })).status, 500);
  assert.equal(profile().marketing_opt_in, false);

  optedIn();
  assert.equal((await api('PATCH', '/api/me', { marketing_opt_in: false })).status, 500);
  assert.equal(profile().marketing_opt_in, false);
  assert.equal(contacts.get(EMAIL)!.unsubscribed, true);
  intercept = () => {};
  await api('PATCH', '/api/me', { marketing_opt_in: false });
  await api('PATCH', '/api/me', { marketing_opt_in: false });
  assert.deepEqual(history(), ['+profile', '-profile']);
});

test('a change made while Resend answers is sent too, and never marked as done by mistake', async () => {
  let once = true;
  intercept = ({ host }) => {
    if (host !== 'api.resend.com' || !once) return;
    once = false;
    Object.assign(profile(), { marketing_opt_in: false, marketing_opt_in_at: new Date(Date.now() + 5).toISOString() });
  };
  await api('PATCH', '/api/me', { marketing_opt_in: true });
  assert.deepEqual(contacts.get(EMAIL), { unsubscribed: true, topic: 'opt_out', segments: [] });
  assert.equal(profile().marketing_sync_pending, false);
});

// --- Sign up -------------------------------------------------------------------

test('sign up keeps the choice in the metadata, only when it is yes', async () => {
  const account = { email: EMAIL, password: 'secret1' };
  assert.equal((await api('POST', '/api/auth/signup', { ...account, marketing_opt_in: true })).status, 201);
  await api('POST', '/api/auth/signup', { ...account, marketing_opt_in: false });
  assert.deepEqual(signups.map((body) => body.data), [{ marketing_opt_in: true }, {}]);
  assert.equal(events().length, 0);
});

test('the first GET /api/me records the sign up consent, once, and never after a withdrawal', async () => {
  users[USER].user_metadata = { marketing_opt_in: true };
  tables.profiles = [];
  assert.equal((await api('GET', '/api/me')).body.marketing_opt_in, true);
  await api('GET', '/api/me');
  assert.deepEqual(history(), ['+signup']);
  assert.equal(
    events()[0].consent_text,
    '¿Quieres recibir novedades y ofertas de Doña Galleta por email? Puedes darte de baja cuando quieras. Sí, quiero',
  );
  await api('PATCH', '/api/me', { marketing_opt_in: false });
  assert.equal((await api('GET', '/api/me')).body.marketing_opt_in, false);
  assert.deepEqual(history(), ['+signup', '-profile']);
});

test('a failure recording the sign up consent does not break GET /api/me, and a "no" stops the retry', async () => {
  users[USER].user_metadata = { marketing_opt_in: true };
  intercept = ({ method, path }) => (method === 'POST' && path.endsWith('/marketing_consent_events') ? reply({ message: 'down' }, 500) : undefined);
  const { status, body } = await api('GET', '/api/me');
  assert.equal(status, 200);
  assert.equal(body.marketing_opt_in, false);
  assert.equal((await api('PATCH', '/api/me', { marketing_opt_in: false })).status, 200);
  intercept = () => {};
  assert.equal((await api('GET', '/api/me')).body.marketing_opt_in, false);
  assert.equal(events().length, 0);
});

// --- Checkout ------------------------------------------------------------------

function fillCart(): void {
  tables.cart_items = [];
  intercept = cartAnd(() => {});
}

/** Answers what placing an order reads, so the real route runs. */
function cartAnd(next: typeof intercept): typeof intercept {
  return (call) => {
    const table = call.path.replace('/rest/v1/', '');
    if (table === 'cart_items' && call.method === 'GET') {
      const product = { id: 'p1', name: 'Bolso', slug: 'bolso', is_active: true, base_price_cents: 1000, customization_schema: [], product_images: [], product_categories: [] };
      const variant = { id: 'v1', product_id: 'p1', name: 'Único', sku: null, is_active: true, price_cents: 1000, price_override_cents: null, products: product };
      return reply([{ id: 'l1', user_id: USER, variant_id: 'v1', quantity: 1, customization: {}, created_at: daysAgo(1), product_variants: variant }]);
    }
    if (table === 'orders' && call.method === 'GET') {
      return reply({ id: 'o1', user_id: USER, status: 'received', created_at: daysAgo(0), shipping_name: 'Ana', order_items: [], order_status_history: [] });
    }
    if (table === 'orders' && call.method === 'POST') return reply({ id: 'o1' }, 201);
    return next(call);
  };
}

const order = { delivery_method: 'pickup', shipping_name: 'Ana', contact_email: 'otra@example.com' };

test('checkout: answering yes accepts for the account email, not the contact email', async () => {
  fillCart();
  const { status, body } = await api('POST', '/api/checkout', { ...order, marketing_opt_in: true, marketing_prompt: 'question' });
  assert.equal(status, 201, JSON.stringify(body));
  assert.deepEqual(events().map((event) => [event.email, event.source]), [[EMAIL, 'checkout']]);
  assert.equal(events()[0].consent_text, QUESTION_CONSENT_TEXT);
  assert.equal(profile().marketing_opt_in, true);
});

test('checkout: the checkbox of older app versions, which send no prompt, stores its own text', async () => {
  for (const prompt of [{}, { marketing_prompt: 'checkbox' }]) {
    fillCart();
    tables.marketing_consent_events = [];
    Object.assign(profile(), { marketing_opt_in: false, marketing_opt_in_at: null });
    assert.equal((await api('POST', '/api/checkout', { ...order, marketing_opt_in: true, ...prompt })).status, 201);
    assert.deepEqual(events().map((event) => [event.source, event.consent_text]), [['checkout', CONSENT_TEXT]]);
  }
});

test('checkout: an unknown prompt is rejected before placing the order', async () => {
  let placed = false;
  const answers = cartAnd(() => {});
  intercept = (call) => {
    if (call.method === 'POST' && call.path.endsWith('/orders')) placed = true;
    return answers(call);
  };
  const { status, body } = await api('POST', '/api/checkout', { ...order, marketing_opt_in: true, marketing_prompt: 'banner' });
  assert.equal(status, 400);
  assert.match(JSON.stringify(body), /marketing_prompt/);
  assert.equal(placed, false);
  assert.equal(events().length, 0);
});

test('checkout: without a yes, nothing is recorded or withdrawn', async () => {
  fillCart();
  assert.equal((await api('POST', '/api/checkout', { ...order, marketing_prompt: 'question' })).status, 201);
  assert.equal(events().length, 0);
  optedIn();
  assert.equal((await api('POST', '/api/checkout', { ...order, marketing_opt_in: false })).status, 201);
  assert.equal((await api('POST', '/api/checkout', order)).status, 201);
  assert.equal(profile().marketing_opt_in, true);
  assert.deepEqual(history(), ['+profile']);
});

test('checkout: the order survives a failure saving the consent', async () => {
  intercept = cartAnd(({ path }) => (path.endsWith('/marketing_consent_events') ? reply({ message: 'down' }, 500) : undefined));
  const { status, body } = await api('POST', '/api/checkout', { ...order, marketing_opt_in: true });
  assert.equal(status, 201);
  assert.equal(body.order.id, 'o1');
  assert.equal(profile().marketing_opt_in, false);
});

// --- Webhook --------------------------------------------------------------------

test('signature: Svix\'s own example, several signatures, wrong, old and missing ones', () => {
  const secret = 'whsec_plJ3nmyCDGBKInavdOK15jsl';
  const body = '{"event_type":"ping","data":{"success":true}}';
  const good = 'v1,rAvfW3dJ/X/qxhsaXPOyyCGmRKsaKWcsNccKXlIktD0=';
  const headers = (signature: string) => new Headers({ 'svix-id': 'msg_loFOjxBNrRLzqYUf', 'svix-timestamp': '1731705121', 'svix-signature': signature });
  const at = 1731705121_000;
  assert.equal(validSignature(secret, headers(good), body, at), true);
  assert.equal(validSignature(secret, headers(`v1,AAAA v2,zzz ${good}`), body, at), true);
  assert.equal(validSignature(secret, headers(good), `${body} `, at), false);
  assert.equal(validSignature(secret, headers(good.replace('v1', 'v2')), body, at), false);
  assert.equal(validSignature(secret, headers(good), body, at + 299_000), true);
  assert.equal(validSignature(secret, headers(good), body, at + 301_000), false);
  assert.equal(validSignature(secret, headers(good), body, at - 301_000), false);
  assert.equal(validSignature(secret, new Headers(), body, at), false);
  assert.equal(validSignature('whsec_', headers(good), body, at), false);
});

test('webhook: a bad or expired signature, or no secret, processes nothing', async () => {
  optedIn();
  assert.equal(await webhook(unsubscribed(), { secret: `whsec_${Buffer.from('other').toString('base64')}` }), 401);
  assert.equal(await webhook(unsubscribed(), { at: Date.now() - 3_600_000 }), 401);
  delete process.env.RESEND_WEBHOOK_SECRET;
  assert.equal(await webhook(unsubscribed()), 500);
  assert.equal(profile().marketing_opt_in, true);
});

test('webhook: unsubscribing withdraws once, however many times it arrives', async () => {
  optedIn();
  const topicOut = { type: 'contact.topics.updated', created_at: new Date().toISOString(), data: { email: 'Ana@Example.com', topics: [{ id: TOPIC, subscription: 'opt_out' }] } };
  assert.equal(await webhook(topicOut), 200);
  assert.equal(await webhook(topicOut), 200);
  assert.equal(await webhook(unsubscribed()), 200);
  assert.equal(profile().marketing_opt_in, false);
  assert.deepEqual(history(), ['+profile', '-resend_unsubscribe']);
  assert.equal(contacts.get(EMAIL)!.unsubscribed, true);
});

test('webhook: a spam complaint withdraws and unsubscribes the contact in Resend', async () => {
  optedIn();
  assert.equal(await webhook({ type: 'email.complained', created_at: new Date().toISOString(), data: { to: [EMAIL, 'nobody@example.com'] } }), 200);
  assert.deepEqual(history(), ['+profile', '-resend_complaint']);
  assert.deepEqual(contacts.get(EMAIL), { unsubscribed: true, topic: 'opt_out', segments: [] });
});

test('webhook: never gives consent, and ignores events that do not matter', async () => {
  optedIn();
  Object.assign(profile(), { marketing_opt_in: false, marketing_opt_in_at: daysAgo(1) });
  addEvent({ granted: false, consent_text: null, created_at: profile().marketing_opt_in_at });
  const at = new Date().toISOString();
  for (const event of [
    { type: 'contact.updated', created_at: at, data: { email: EMAIL, unsubscribed: false } },
    { type: 'contact.topics.updated', created_at: at, data: { email: EMAIL, topics: [{ id: TOPIC, subscription: 'opt_in' }] } },
    { type: 'contact.created', created_at: at, data: { email: EMAIL, unsubscribed: false } },
    { type: 'email.delivered', created_at: at, data: { to: [EMAIL] } },
    { type: 'contact.topics.updated', data: null },
    null,
  ]) {
    assert.equal(await webhook(event), 200);
  }
  assert.equal(profile().marketing_opt_in, false);
  assert.equal(events().length, 2);
});

test('webhook: another topic, a late event and a changed account email are ignored', async () => {
  optedIn();
  await webhook({ type: 'contact.topics.updated', created_at: new Date().toISOString(), data: { email: EMAIL, topics: [{ id: 'other', subscription: 'opt_out' }] } });
  await webhook(unsubscribed(daysAgo(11)));
  assert.equal(profile().marketing_opt_in, true);
  users[USER].email = 'new@example.com';
  await webhook(unsubscribed());
  assert.equal(profile().marketing_opt_in, true);
});

test('webhook: a database failure answers 500 so Resend tries again, and the retry completes the record', async () => {
  optedIn();
  intercept = ({ method, path }) => (method === 'POST' && path.endsWith('/marketing_consent_events') ? reply({ code: '23514', message: 'x' }, 400) : undefined);
  assert.equal(await webhook(unsubscribed()), 500);
  assert.equal(profile().marketing_opt_in, false);
  intercept = () => {};
  assert.equal(await webhook(unsubscribed()), 200);
  assert.deepEqual(history(), ['+profile', '-resend_unsubscribe']);
});

// --- Deleting the account ----------------------------------------------------------

test('deleting the account removes the contact; Resend failing does not block it', async () => {
  optedIn();
  assert.equal((await api('DELETE', '/api/me', { password: 'secret1' })).status, 200);
  assert.equal(contacts.size, 0);
  assert.equal(users[USER], undefined);

  users[USER] = { id: USER, email: EMAIL, user_metadata: {} };
  tables.profiles = [{ id: USER, role: 'customer' }];
  optedIn();
  intercept = ({ host }) => (host === 'api.resend.com' ? reply({}, 500) : undefined);
  assert.equal((await api('DELETE', '/api/me', { password: 'secret1' })).status, 200);
  assert.equal(users[USER], undefined);
});

// --- Daily job ----------------------------------------------------------------------

test('daily job: sends pending changes', async () => {
  optedIn();
  contacts.clear();
  profile().marketing_sync_pending = true;
  await runDailyJob();
  assert.equal(contacts.get(EMAIL)!.topic, 'opt_in');
  assert.equal(profile().marketing_sync_pending, false);
});

test('daily job: deleted accounts lose their contact and are stamped, unless the email is in use again', async () => {
  addEvent({ user_id: null, email: 'gone@example.com' });
  addEvent({ user_id: null, email: 'back@example.com' });
  addEvent({ user_id: USER, email: 'back@example.com' });
  addEvent({ user_id: null, email: 'fails@example.com' });
  for (const email of ['gone', 'back', 'fails']) contacts.set(`${email}@example.com`, { unsubscribed: false, topic: 'opt_in', segments: [] });
  intercept = ({ host, path }) => (host === 'api.resend.com' && path.includes('fails') ? reply({}, 500) : undefined);
  await runDailyJob();
  assert.deepEqual([...contacts.keys()], ['back@example.com', 'fails@example.com']);
  assert.deepEqual(events().map((event) => event.account_deleted_at !== null), [true, true, false, false]);
});

test('daily job: without Resend it still stamps deleted accounts', async () => {
  delete process.env.RESEND_API_KEY;
  addEvent({ user_id: null });
  await runDailyJob();
  assert.ok(events()[0].account_deleted_at);
  assert.equal(resendCalls.length, 0);
});

test('daily job: purges only what was stamped more than 3 years ago', async () => {
  addEvent({ user_id: null, account_deleted_at: daysAgo(3 * 366 + 1) });
  addEvent({ user_id: null, account_deleted_at: daysAgo(3 * 365 - 2) });
  addEvent({ created_at: daysAgo(5000) });
  await runDailyJob();
  assert.deepEqual(events().map((event) => event.id), [2, 3]);
});

test('daily job: a step that fails does not stop the others (run by the Worker\'s cron)', async () => {
  addEvent({ user_id: null, account_deleted_at: daysAgo(2000) });
  intercept = ({ method, path }) => (method === 'GET' && path.startsWith('/rest/') ? reply({ message: 'down' }, 500) : undefined);
  await worker.scheduled();
  assert.equal(events().length, 0);
  assert.equal(errors.mock.callCount(), 2);
});

test('daily job: a full run stays within 50 requests', async () => {
  tables.profiles = [];
  for (let i = 0; i < 30; i++) {
    tables.profiles.push({ id: `p${i}`, marketing_opt_in: true, marketing_opt_in_at: daysAgo(1), marketing_sync_pending: true });
    addEvent({ user_id: `p${i}`, email: `p${i}@example.com` });
    addEvent({ user_id: null, email: `d${i}@example.com` });
    contacts.set(`p${i}@example.com`, { unsubscribed: true, topic: null, segments: [] });
  }
  process.env.RESEND_SEGMENT_ID = 'seg-1';
  let requests = 0;
  intercept = () => void requests++;
  await runDailyJob();
  assert.equal(requests, 44);
});

/** A top-level text constant of the app, made of adjacent string literals. */
function appText(name: string): string {
  const dart = readFileSync(join(__dirname, '../../app/lib/widgets/marketing_consent.dart'), 'utf8');
  const [, literals] = new RegExp(`const ${name} =([^;]*);`).exec(dart) ?? assert.fail(`${name} not found`);
  return [...literals.matchAll(/'([^']*)'/g)].map(([, part]) => part).join('');
}

test('the stored consent text is the one next to the app\'s checkbox', () => {
  assert.equal(appText('marketingConsentText'), CONSENT_TEXT);
});

test('the stored question consent text is the app\'s question and its "yes" answer', () => {
  assert.equal(`${appText('marketingQuestionText')} ${appText('marketingYesText')}`, QUESTION_CONSENT_TEXT);
});
