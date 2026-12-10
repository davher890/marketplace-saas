-- =============================================================================
-- Products: an optional title for Google (the page's <title>), e.g.
-- "Marcapáginas personalizado con nombre"; without one, the product's name.
-- Same as categories.seo_title (20261208000016).
-- =============================================================================

alter table dona_galleta.products
  add column if not exists seo_title text
    check (seo_title is null or char_length(seo_title) <= 70);
