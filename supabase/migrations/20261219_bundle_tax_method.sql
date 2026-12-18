-- ============================================================================
-- 20261219_bundle_tax_method.sql  (run on DEV first; add to first prod setup)
-- Bundles: the bundle carries the price and the GST; its items go on the bill
-- at Rs 0. How the bundle's GST rate is chosen is set per bundle:
--   'principal'    = GST rate of the principal item (composite supply)
--   'highest'      = highest GST rate among the items (mixed supply)
--   'charged_item' = buy-one-get-one: the charged item carries the whole value
--   'custom'       = a rate (and HSN) typed for this bundle
-- No check constraint on the method on purpose: new methods can be added in
-- Dart (kBundleTaxMethods in bundle_repository.dart) without a DB change.
-- Additive only. Safe to run twice.
-- ============================================================================

alter table public.products
  add column if not exists bundle_tax_method text not null default 'principal',
  -- principal item (option 1) / charged item (option 3); null = highest-priced item
  add column if not exists bundle_main_product_id uuid
      references public.products(id) on delete set null,
  -- option 4 (custom): rate and HSN for the whole bundle
  add column if not exists bundle_tax_rate numeric(5,2),
  add column if not exists bundle_hsn text;

alter table public.products drop constraint if exists products_bundle_tax_rate_chk;
alter table public.products add constraint products_bundle_tax_rate_chk
  check (bundle_tax_rate is null or (bundle_tax_rate >= 0 and bundle_tax_rate <= 100));

-- ----------------------------------------------------------------------------
-- Non-stock items: keep stock at 0 SILENTLY instead of raising an error.
-- Reason: the bundle line now goes on the bill with the bundle's own
-- product_id. If the sales stock trigger subtracts stock for every line,
-- the old version raised "This item does not track stock" and the whole
-- invoice failed. The app (Inventory screen, StockUpdateSheet) still tells
-- the user that the item does not track stock.
-- (old version, from 20261218_no_stock_for_services.sql, kept for reference)
--   if tg_op = 'UPDATE' and coalesce(old.track_inventory, true) = false
--      and coalesce(new.stock_qty, 0) <> coalesce(old.stock_qty, 0)
--      and coalesce(new.stock_qty, 0) <> 0 then
--     raise exception 'This item does not track stock (service, bundle or non-stock item).'
--       using errcode = 'P0001';
--   end if;
-- ----------------------------------------------------------------------------
create or replace function public.block_stock_on_non_stock_items()
returns trigger
language plpgsql
as $$
begin
  if coalesce(new.track_inventory, true) = false then
    new.stock_qty := 0; -- services, bundles, non-stock items never hold stock
  end if;
  return new;
end;
$$;

-- ── Check (should show your bundles with method 'principal') ────────────────
select name, bundle_tax_method, bundle_main_product_id, bundle_tax_rate, bundle_hsn
from public.products
where is_bundle = true;
