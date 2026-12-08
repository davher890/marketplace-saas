-- =============================================================================
-- Categories: an optional title for Google (the page's <title>), e.g.
-- "Bolsos personalizados con iniciales"; without one, the category's name.
-- The description may now carry formatting (**negrita**, *cursiva*,
-- __subrayado__, see server/services/richText.ts) and be longer (3000).
-- =============================================================================

alter table dona_galleta.categories
  add column if not exists seo_title text
    check (seo_title is null or char_length(seo_title) <= 70);
