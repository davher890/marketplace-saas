-- =============================================================================
-- New order status "ready" (Listo): the order is made and packed, waiting to
-- be sent or picked up.
--   received → processing → ready → shipped → delivered   (or cancelled)
-- =============================================================================

alter type dona_galleta.order_status add value if not exists 'ready' after 'processing';
