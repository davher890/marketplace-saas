-- =============================================================================
-- Profiles: the customer's birth date (optional), so the shop can give them
-- something on their birthday. Customers set it from "Mi perfil"; the API
-- refuses dates in the future.
-- =============================================================================

alter table dona_galleta.profiles
  add column if not exists birth_date date
    check (birth_date is null or birth_date >= date '1900-01-01');

-- Like full_name and phone, customers may write it on their own row (RLS).
grant insert (birth_date) on dona_galleta.profiles to authenticated;
grant update (birth_date) on dona_galleta.profiles to authenticated;
