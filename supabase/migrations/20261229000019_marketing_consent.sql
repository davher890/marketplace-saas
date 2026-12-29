-- =============================================================================
-- Marketing consent: who accepted the shop's promotional emails (sent with
-- Resend Broadcasts), and the proof of it.
--
-- * profiles.marketing_opt_in: the current state. Nobody is opted in until they
--   tick the box, so existing customers start as false.
-- * profiles.marketing_opt_in_at: when that state last changed; null means it
--   never has (leaving the box unticked writes nothing).
-- * profiles.marketing_sync_pending: the state hasn't reached Resend yet; the
--   API's daily job tries again.
-- * marketing_consent_events: one row each time the customer accepts or
--   withdraws. It is the proof of consent: which email, when, where (source)
--   and the exact text accepted (consent_text, null when withdrawing).
--     source: 'signup' | 'checkout' | 'profile'  the shop's own checkboxes;
--             'resend_unsubscribe'  the unsubscribe link in an email;
--             'resend_complaint'    the email was marked as spam.
--
-- The history is kept for 3 years after the customer deletes their account:
-- deleting it sets user_id to null, the API's daily job then makes sure the
-- contact is gone from Resend and stamps account_deleted_at, and it deletes the
-- rows stamped more than 3 years ago.
--
-- Customers can read their own state, but only the API (service role) writes it,
-- and it must always add the event too: the database does not enforce that.
--
-- Run before deploying the API that uses them. Safe to run more than once.
-- =============================================================================

alter table dona_galleta.profiles
  add column if not exists marketing_opt_in boolean not null default false,
  add column if not exists marketing_opt_in_at timestamptz,
  add column if not exists marketing_sync_pending boolean not null default false;

-- Opted in always has a date.
alter table dona_galleta.profiles drop constraint if exists profiles_marketing_opt_in_check;
alter table dona_galleta.profiles
  add constraint profiles_marketing_opt_in_check
  check (not marketing_opt_in or marketing_opt_in_at is not null);

-- Unlike full_name, phone and birth_date, customers get no insert or update
-- grant on these columns. Reading them is covered by "Users read own profile".
revoke
  insert (marketing_opt_in, marketing_opt_in_at, marketing_sync_pending),
  update (marketing_opt_in, marketing_opt_in_at, marketing_sync_pending)
  on dona_galleta.profiles from anon, authenticated;

-- Daily job: the profiles still to be sent to Resend.
create index if not exists profiles_marketing_sync_pending_idx
  on dona_galleta.profiles (id) where marketing_sync_pending;

create table if not exists dona_galleta.marketing_consent_events (
  -- Increasing, so it also orders events with the same created_at.
  id                  bigint generated always as identity primary key,
  -- Null once the customer deletes their account.
  user_id             uuid references auth.users (id) on delete set null,
  -- The address the consent was for, in lowercase.
  email               text not null check (email = lower(email) and email <> ''),
  granted             boolean not null,
  source              text not null check (
    source in ('signup', 'checkout', 'profile', 'resend_unsubscribe', 'resend_complaint')
  ),
  consent_text        text,
  created_at          timestamptz not null default now(),
  -- Set by the daily job; the 3 years count from here.
  account_deleted_at  timestamptz,
  constraint marketing_consent_events_text check (
    (granted and consent_text is not null and length(trim(consent_text)) > 0)
    or (not granted and consent_text is null)
  ),
  -- The history of an existing account can't be marked for deletion.
  constraint marketing_consent_events_deleted check (
    account_deleted_at is null or user_id is null
  )
);

-- A customer's history, latest first.
create index if not exists marketing_consent_events_user_idx
  on dona_galleta.marketing_consent_events (user_id, id desc);

-- "Whose email is this?", for Resend's webhooks: the latest event wins.
create index if not exists marketing_consent_events_email_idx
  on dona_galleta.marketing_consent_events (email, id desc);

-- Daily job: rows of deleted accounts still to be stamped, and rows to purge.
create index if not exists marketing_consent_events_unstamped_idx
  on dona_galleta.marketing_consent_events (id)
  where user_id is null and account_deleted_at is null;
create index if not exists marketing_consent_events_purge_idx
  on dona_galleta.marketing_consent_events (account_deleted_at)
  where account_deleted_at is not null;

-- No policies: only the API (service role) can use it. It can add, read, purge
-- and stamp account_deleted_at, but not rewrite what was consented.
alter table dona_galleta.marketing_consent_events enable row level security;
revoke all on dona_galleta.marketing_consent_events from anon, authenticated, service_role;
revoke all on sequence dona_galleta.marketing_consent_events_id_seq from anon, authenticated;
grant select, insert, delete on dona_galleta.marketing_consent_events to service_role;
grant update (account_deleted_at) on dona_galleta.marketing_consent_events to service_role;

notify pgrst, 'reload schema';
