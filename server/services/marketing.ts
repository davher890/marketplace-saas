import { createHmac, timingSafeEqual } from 'node:crypto';

import type { AuthUser } from '../auth';
import { badRequest, HttpError } from '../http';
import { check, now, supabaseAdmin, unwrap } from '../supabase';

// Consent for the shop's promotional emails, and Resend's contacts. This is
// the only file that knows about either.
//
// The emails are sent by hand with Resend Broadcasts, which has its own list of
// contacts and its own unsubscribe link. The truth is in our database
// (profiles.marketing_opt_in, plus marketing_consent_events as the proof);
// Resend's contacts are a copy of it:
//
//   shop → Resend  every change is sent right away; if that fails, the profile
//                  stays marketing_sync_pending and the daily job tries again.
//   Resend → shop  the webhook tells us about unsubscribes and spam complaints.
//                  It can only withdraw consent, never give it.
//
//   RESEND_API_KEY         the same key as the order emails; it needs full access
//   RESEND_TOPIC_ID        the promotional emails' Topic, "Opt-out" by default
//   RESEND_SEGMENT_ID      optional: the Segment broadcasts are sent to. Resend
//                          only sends a broadcast to contacts in its segment
//   RESEND_WEBHOOK_SECRET  signing secret of the webhook (whsec_...)
//
// Without the key or the topic nothing is sent to Resend, and the changes wait.
// Logs carry user ids, never email addresses.

// What the customer accepts, exactly as the app shows it: stored with each
// consent as proof. Change it here and in the app together.

/** The checkbox in "Mi perfil", and at checkout in older versions of the app. */
export const CONSENT_TEXT =
  'Quiero recibir novedades y ofertas de Doña Galleta por email. Puedo darme de baja cuando quiera.';

/** Sign up and checkout ask a Yes/No question instead: the question, a space and the "yes" answer. */
export const QUESTION_CONSENT_TEXT =
  '¿Quieres recibir novedades y ofertas de Doña Galleta por email? Puedes darte de baja cuando quieras. Sí, quiero';

/** How checkout asked: it decides which of the two texts is stored. */
export const MARKETING_PROMPTS = ['question', 'checkbox'] as const;
export type MarketingPrompt = (typeof MARKETING_PROMPTS)[number];

type GrantSource = 'signup' | 'checkout' | 'profile';
type WithdrawalSource = 'profile' | 'resend_unsubscribe' | 'resend_complaint';
type Customer = Pick<AuthUser, 'id' | 'email' | 'fullName'>;

interface ConsentState {
  marketing_opt_in: boolean;
  /** When it last changed; null if it never has. */
  marketing_opt_in_at: string | null;
}

interface ConsentEvent {
  user_id: string | null;
  email: string;
  granted: boolean;
  created_at: string;
}

// -----------------------------------------------------------------------------
// Database
// -----------------------------------------------------------------------------

async function readState(userId: string): Promise<ConsentState | null> {
  return unwrap(
    await supabaseAdmin()
      .from('profiles')
      .select('marketing_opt_in, marketing_opt_in_at')
      .eq('id', userId)
      .maybeSingle(),
  ) as ConsentState | null;
}

async function latestEventOf(userId: string): Promise<ConsentEvent | null> {
  return unwrap(
    await supabaseAdmin()
      .from('marketing_consent_events')
      .select('user_id, email, granted, created_at')
      .eq('user_id', userId)
      .order('id', { ascending: false })
      .limit(1)
      .maybeSingle(),
  ) as ConsentEvent | null;
}

async function insertWithdrawal(userId: string, email: string, source: WithdrawalSource, at: string): Promise<void> {
  const { error } = await supabaseAdmin()
    .from('marketing_consent_events')
    .insert({ user_id: userId, email, granted: false, source, consent_text: null, created_at: at });
  check(error);
}

/**
 * Records the consent (first the proof, with the text that [prompt] showed,
 * then the state) and tells Resend. Does nothing if the customer had already
 * accepted. Throws if it can't be saved.
 */
async function grant(customer: Customer, source: GrantSource, prompt: MarketingPrompt): Promise<void> {
  const db = supabaseAdmin();
  let state = await readState(customer.id);
  if (!state) {
    // The profile is created on the first GET /api/me; don't depend on it.
    const { error } = await db
      .from('profiles')
      .upsert({ id: customer.id, full_name: customer.fullName }, { onConflict: 'id', ignoreDuplicates: true });
    check(error);
    state = { marketing_opt_in: false, marketing_opt_in_at: null };
  }
  if (state.marketing_opt_in) return;
  // The "yes" given at sign up only counts until the customer decides again.
  if (source === 'signup' && state.marketing_opt_in_at !== null) return;

  const email = customer.email?.toLowerCase();
  if (!email) throw badRequest('This account has no email');
  // The same time in both tables: withdraw() compares them.
  const at = now();
  const consentText = prompt === 'question' ? QUESTION_CONSENT_TEXT : CONSENT_TEXT;
  const event = unwrap(
    await db
      .from('marketing_consent_events')
      .insert({ user_id: customer.id, email, granted: true, source, consent_text: consentText, created_at: at })
      .select('id')
      .single(),
  ) as { id: number };

  let update = db
    .from('profiles')
    .update({ marketing_opt_in: true, marketing_opt_in_at: at, marketing_sync_pending: true })
    .eq('id', customer.id)
    .eq('marketing_opt_in', false);
  if (source === 'signup') update = update.is('marketing_opt_in_at', null);
  const updated = unwrap(await update.select('id')) as { id: string }[];
  if (updated.length === 0) {
    // Another request changed it in the meantime, so this consent never took effect.
    check((await db.from('marketing_consent_events').delete().eq('id', event.id)).error);
    return;
  }
  await syncWithResend(customer.id, email);
}

/**
 * Withdraws the consent (first the state, so it always takes effect, then the
 * record of it) and tells Resend. Does nothing if there is nothing to
 * withdraw, or if the customer accepted again after [until].
 */
async function withdraw(userId: string, email: string, source: WithdrawalSource, until?: string): Promise<void> {
  const at = now();
  let update = supabaseAdmin()
    .from('profiles')
    .update({ marketing_opt_in: false, marketing_opt_in_at: at, marketing_sync_pending: true })
    .eq('id', userId)
    .eq('marketing_opt_in', true);
  if (until) update = update.lte('marketing_opt_in_at', until);
  const updated = unwrap(await update.select('id')) as { id: string }[];

  if (updated.length === 0) {
    // Already withdrawn. If saving the record failed last time, add it now:
    // the latest event is still a consent older than the state.
    const state = await readState(userId);
    if (!state || state.marketing_opt_in || !state.marketing_opt_in_at) return;
    const latest = await latestEventOf(userId);
    if (latest?.granted && new Date(latest.created_at) < new Date(state.marketing_opt_in_at)) {
      await insertWithdrawal(userId, email, source, state.marketing_opt_in_at);
    }
    return;
  }

  try {
    await insertWithdrawal(userId, email, source, at);
  } finally {
    // Even without the record: the emails must stop.
    await syncWithResend(userId, email);
  }
}

// -----------------------------------------------------------------------------
// Consent given or withdrawn in the shop
// -----------------------------------------------------------------------------

/** The switch in "Mi perfil". Throws if it can't be saved; Resend may catch up later. */
export async function setConsentFromProfile(user: AuthUser, granted: boolean): Promise<void> {
  if (granted) return grant(user, 'profile', 'checkbox');
  if (user.marketingOptIn) {
    // Accepted at sign up but maybe not recorded yet: a "no" now must stop that.
    const { error } = await supabaseAdmin()
      .from('profiles')
      .update({ marketing_opt_in_at: now() })
      .eq('id', user.id)
      .is('marketing_opt_in_at', null);
    check(error);
  }
  const latest = await latestEventOf(user.id);
  if (latest) await withdraw(user.id, latest.email, 'profile');
}

/** The "yes" given at checkout, for the account's email. Never throws: the order is already placed. */
export async function grantFromCheckout(user: AuthUser, prompt: MarketingPrompt): Promise<void> {
  try {
    await grant(user, 'checkout', prompt);
  } catch (error) {
    console.error(`Could not save the marketing consent of user ${user.id} at checkout`, error);
  }
}

/** The "yes" given at sign up, once the account is confirmed. Never throws: the next GET /api/me tries again. */
export async function grantFromSignup(user: AuthUser): Promise<void> {
  try {
    await grant(user, 'signup', 'question');
  } catch (error) {
    console.error(`Could not save the marketing consent of user ${user.id} from sign up`, error);
  }
}

// -----------------------------------------------------------------------------
// Resend contacts
// -----------------------------------------------------------------------------

interface ResendConfig {
  apiKey: string;
  topicId: string;
  segmentId: string | null;
}

function resendConfig(): ResendConfig | null {
  const apiKey = process.env.RESEND_API_KEY;
  const topicId = process.env.RESEND_TOPIC_ID;
  return apiKey && topicId ? { apiKey, topicId, segmentId: process.env.RESEND_SEGMENT_ID || null } : null;
}

/** One API call. Returns its status if it's OK or one of [accepted]; throws otherwise. */
async function resend(
  config: ResendConfig,
  signal: AbortSignal,
  method: string,
  path: string,
  body?: unknown,
  accepted: number[] = [],
): Promise<number> {
  const response = await fetch(`https://api.resend.com${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${config.apiKey}`,
      'Content-Type': 'application/json',
      // Resend rejects requests without one, and Workers don't add it.
      'User-Agent': 'dona-galleta/1.0',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal,
  });
  const answer = await response.text();
  if (response.ok || accepted.includes(response.status)) return response.status;
  // Only the error's name: its message may quote the address.
  const name = /"name"\s*:\s*"(\w+)"/.exec(answer)?.[1] ?? 'unknown error';
  throw new Error(`Resend answered ${response.status} (${name}) to ${method} contacts`);
}

/** A slow Resend must not hold the request for long: one limit for all the calls of a change. */
const timeLimit = () => AbortSignal.timeout(15_000);

/**
 * Makes the contact match the consent. Only the email is sent. Updating comes
 * first because Resend doesn't document what creating an existing contact does.
 */
async function pushContact(config: ResendConfig, email: string, optedIn: boolean): Promise<void> {
  const contact = `/contacts/${encodeURIComponent(email)}`;
  const topics = [{ id: config.topicId, subscription: optedIn ? 'opt_in' : 'opt_out' }];
  const signal = timeLimit();

  // `unsubscribed` too, not just the topic: a broadcast sent without a topic
  // goes to every contact who isn't unsubscribed.
  const status = await resend(config, signal, 'PATCH', contact, { unsubscribed: !optedIn }, [404]);
  if (status !== 404) {
    // The body is the list itself (as Resend's OpenAPI file and SDKs have it).
    await resend(config, signal, 'PATCH', `${contact}/topics`, topics);
    if (optedIn && config.segmentId) {
      await resend(config, signal, 'POST', `${contact}/segments/${config.segmentId}`, undefined, [409]);
    }
  } else if (optedIn) {
    await resend(config, signal, 'POST', '/contacts', {
      email,
      unsubscribed: false,
      topics,
      ...(config.segmentId ? { segments: [{ id: config.segmentId }] } : {}),
    });
  }
}

async function deleteContact(config: ResendConfig, email: string): Promise<void> {
  await resend(config, timeLimit(), 'DELETE', `/contacts/${encodeURIComponent(email)}`, undefined, [404]);
}

async function setPending(userId: string): Promise<void> {
  check((await supabaseAdmin().from('profiles').update({ marketing_sync_pending: true }).eq('id', userId)).error);
}

/** Sends [state] to Resend and clears the pending mark. False if the state changed meanwhile. */
async function pushState(config: ResendConfig, userId: string, email: string, state: ConsentState): Promise<boolean> {
  await pushContact(config, email, state.marketing_opt_in);
  const cleared = unwrap(
    await supabaseAdmin()
      .from('profiles')
      .update({ marketing_sync_pending: false })
      .eq('id', userId)
      .eq('marketing_opt_in', state.marketing_opt_in)
      .eq('marketing_opt_in_at', state.marketing_opt_in_at)
      .select('id'),
  ) as { id: string }[];
  return cleared.length > 0;
}

/** Sends the current consent to Resend. Never throws: what fails is left for the daily job. */
async function syncWithResend(userId: string, email: string): Promise<void> {
  try {
    const config = resendConfig();
    if (!config) return;
    // If it changed while we were sending it, ours may have arrived last: send
    // the new state, even if the other request already did.
    for (let attempt = 0; attempt < 2; attempt++) {
      const state = await readState(userId);
      if (!state?.marketing_opt_in_at) return;
      if (await pushState(config, userId, email, state)) return;
    }
    await setPending(userId);
  } catch (error) {
    console.error(`Could not update the Resend contact of user ${userId}; the daily job will try again`, error);
  }
}

/**
 * Removes the customer's contact before their account is deleted. Never throws:
 * what fails here is finished by the daily job.
 */
export async function forgetContact(userId: string): Promise<void> {
  try {
    const config = resendConfig();
    if (!config) return;
    const latest = await latestEventOf(userId);
    if (!latest) return; // Never accepted: Resend doesn't have them.
    // If deleting the account fails after this, the daily job restores the contact.
    await setPending(userId);
    await deleteContact(config, latest.email);
  } catch (error) {
    console.error(`Could not delete the Resend contact of user ${userId}; the daily job will try again`, error);
  }
}

// -----------------------------------------------------------------------------
// Resend webhooks
// -----------------------------------------------------------------------------

const TOLERANCE_SECONDS = 5 * 60;

/**
 * Whether the request comes from Resend (it signs with Svix's scheme,
 * https://docs.svix.com/receiving/verifying-payloads/how-manual): an HMAC of
 * "id.timestamp.body", with a timestamp close to ours so an old request can't
 * be replayed. [body] must be the raw text received.
 */
export function validSignature(secret: string, headers: Headers, body: string, at = Date.now()): boolean {
  const id = headers.get('svix-id');
  const timestamp = headers.get('svix-timestamp');
  const signatures = headers.get('svix-signature');
  if (!id || !timestamp || !signatures || !/^\d+$/.test(timestamp)) return false;
  if (Math.abs(at / 1000 - Number(timestamp)) > TOLERANCE_SECONDS) return false;

  const key = Buffer.from(secret.replace(/^whsec_/, ''), 'base64');
  if (key.length === 0) return false;
  const expected = createHmac('sha256', key).update(`${id}.${timestamp}.${body}`).digest();
  return signatures.split(' ').some((entry) => {
    const [version, signature] = entry.split(',');
    if (version !== 'v1' || !signature) return false;
    const given = Buffer.from(signature, 'base64');
    return given.length === expected.length && timingSafeEqual(given, expected);
  });
}

interface ResendEvent {
  type?: unknown;
  created_at?: unknown;
  data?: { email?: unknown; unsubscribed?: unknown; topics?: unknown; to?: unknown } | null;
}

/** Who an event withdraws the consent of, and why; null for events that don't matter. */
function withdrawalIn(event: ResendEvent): { emails: string[]; source: WithdrawalSource } | null {
  const data = event.data ?? {};
  const emails = (value: unknown) =>
    (Array.isArray(value) ? value : [value])
      .filter((email): email is string => typeof email === 'string' && email !== '')
      .map((email) => email.trim().toLowerCase());

  switch (event.type) {
    case 'contact.updated':
      return data.unsubscribed === true ? { emails: emails(data.email), source: 'resend_unsubscribe' } : null;
    case 'contact.topics.updated': {
      const topicId = process.env.RESEND_TOPIC_ID;
      const topics = (Array.isArray(data.topics) ? data.topics : []) as ({ id?: unknown; subscription?: unknown } | null)[];
      return topicId && topics.some((topic) => topic?.id === topicId && topic.subscription === 'opt_out')
        ? { emails: emails(data.email), source: 'resend_unsubscribe' }
        : null;
    }
    // Also sent for order emails: whoever marks those as spam doesn't want
    // promotions either. Order emails are still sent.
    case 'email.complained':
      return { emails: emails(data.to), source: 'resend_complaint' };
    default:
      return null;
  }
}

async function withdrawByEmail(email: string, source: WithdrawalSource, until?: string): Promise<void> {
  const latest = unwrap(
    await supabaseAdmin()
      .from('marketing_consent_events')
      .select('user_id')
      .eq('email', email)
      .not('user_id', 'is', null)
      .order('id', { ascending: false })
      .limit(1)
      .maybeSingle(),
  ) as { user_id: string } | null;
  if (!latest) return; // Never accepted, or the account is gone.

  const { data, error } = await supabaseAdmin().auth.admin.getUserById(latest.user_id);
  if (error && error.status !== 404) throw error;
  if (data.user?.email?.toLowerCase() !== email) return;
  await withdraw(latest.user_id, email, source, until);
}

/**
 * Handles a webhook. It only ever withdraws consent. Safe to receive twice,
 * late, or as the echo of our own changes. Any answer other than 2xx makes
 * Resend send it again later.
 */
export async function handleResendWebhook(headers: Headers, body: string): Promise<{ received: true }> {
  const secret = process.env.RESEND_WEBHOOK_SECRET;
  if (!secret) throw new HttpError(500, 'Server is missing RESEND_WEBHOOK_SECRET');
  if (!validSignature(secret, headers, body)) throw new HttpError(401, 'Invalid signature', 'invalid_signature');

  let event: ResendEvent | null;
  try {
    event = JSON.parse(body) as ResendEvent | null;
  } catch {
    throw badRequest('Body must be valid JSON');
  }
  const withdrawal = event && withdrawalIn(event);
  if (!withdrawal) return { received: true };

  // Without a readable date, withdraw anyway: it's the safe side.
  const happenedAt = typeof event?.created_at === 'string' ? new Date(event.created_at) : null;
  const until = happenedAt && !Number.isNaN(happenedAt.getTime()) ? happenedAt.toISOString() : undefined;
  try {
    for (const email of new Set(withdrawal.emails)) await withdrawByEmail(email, withdrawal.source, until);
  } catch (error) {
    // Always a 5xx (some database errors would be a 4xx otherwise).
    console.error(`Could not process Resend's ${String(event?.type)} webhook`, error);
    throw new HttpError(500, 'Could not process the event');
  }
  return { received: true };
}

// -----------------------------------------------------------------------------
// Daily job (worker/index.ts → scheduled)
// -----------------------------------------------------------------------------

// A run may make 50 requests on Cloudflare's free plan, database included. At
// worst: 2 + 4 per profile, 3 + 1 per deleted account, 1 to purge = 44. What
// doesn't fit waits for the next day.
const PROFILES_PER_RUN = 7;
const DELETED_PER_RUN = 10;
const HISTORY_YEARS = 3;

/** Resend allows 10 requests per second, and each contact takes up to 3. */
const pause = () => new Promise((resolve) => setTimeout(resolve, 300));

async function retryPendingSyncs(): Promise<void> {
  const config = resendConfig();
  if (!config) return;
  const db = supabaseAdmin();
  const profiles = unwrap(
    await db
      .from('profiles')
      .select('id, marketing_opt_in, marketing_opt_in_at')
      .eq('marketing_sync_pending', true)
      .not('marketing_opt_in_at', 'is', null)
      .order('marketing_opt_in_at', { ascending: true })
      .limit(PROFILES_PER_RUN),
  ) as (ConsentState & { id: string })[];
  if (profiles.length === 0) return;

  const events = unwrap(
    await db
      .from('marketing_consent_events')
      .select('user_id, email')
      .in('user_id', profiles.map((profile) => profile.id))
      .order('id', { ascending: false }),
  ) as { user_id: string; email: string }[];

  for (const profile of profiles) {
    try {
      const email = events.find((event) => event.user_id === profile.id)?.email;
      if (!email) continue;
      if (!(await pushState(config, profile.id, email, profile))) await setPending(profile.id);
    } catch (error) {
      console.error(`Could not update the Resend contact of user ${profile.id}`, error);
    }
    await pause();
  }
}

/** Removes deleted accounts' contacts and starts counting the years their history is kept. */
async function closeDeletedAccounts(): Promise<void> {
  const db = supabaseAdmin();
  const unstamped = unwrap(
    await db
      .from('marketing_consent_events')
      .select('email')
      .is('user_id', null)
      .is('account_deleted_at', null)
      .order('id', { ascending: true })
      .limit(200),
  ) as { email: string }[];
  const emails = [...new Set(unstamped.map((event) => event.email))].slice(0, DELETED_PER_RUN);
  if (emails.length === 0) return;

  const config = resendConfig();
  let done = emails;
  if (config) {
    const events = unwrap(
      await db
        .from('marketing_consent_events')
        .select('user_id, email')
        .in('email', emails)
        .order('id', { ascending: false }),
    ) as { user_id: string | null; email: string }[];
    done = [];
    for (const email of emails) {
      // Signed up again with the same address: the contact is the new account's.
      const live = Boolean(events.find((event) => event.email === email)?.user_id);
      try {
        if (!live) {
          await deleteContact(config, email);
          await pause();
        }
        done.push(email);
      } catch (error) {
        console.error('Could not delete the Resend contact of a deleted account', error);
      }
    }
  }
  if (done.length === 0) return;
  const { error } = await db
    .from('marketing_consent_events')
    .update({ account_deleted_at: now() })
    .in('email', done)
    .is('user_id', null)
    .is('account_deleted_at', null);
  check(error);
}

async function purgeOldHistory(): Promise<void> {
  const cutoff = new Date();
  cutoff.setUTCFullYear(cutoff.getUTCFullYear() - HISTORY_YEARS);
  const { error } = await supabaseAdmin()
    .from('marketing_consent_events')
    .delete()
    .lt('account_deleted_at', cutoff.toISOString());
  check(error);
}

/** Once a day. Never throws, and a step that fails doesn't stop the others. */
export async function runDailyJob(): Promise<void> {
  const steps = { retryPendingSyncs, closeDeletedAccounts, purgeOldHistory };
  for (const [name, step] of Object.entries(steps)) {
    try {
      await step();
    } catch (error) {
      console.error(`Marketing daily job: ${name} failed`, error);
    }
  }
}
