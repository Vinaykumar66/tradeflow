-- =====================================================================
-- TradeFlow – services / non-stock items never hold stock (2026-12-18)
-- Why: the Inventory screen let you add stock to a service. The app will
-- hide these items there; this rule makes the database refuse it too.
-- Run on DEV in the SQL Editor. Safe to run more than once.
-- =====================================================================

-- 1. Clear stock already put on services, bundles and non-stock items
update public.products
   set stock_qty = 0
 where coalesce(track_inventory, true) = false
   and coalesce(stock_qty, 0) <> 0;

-- 2. Refuse any later stock change on them
create or replace function public.block_stock_on_non_stock_items()
returns trigger
language plpgsql
as $$
begin
  if coalesce(new.track_inventory, true) = false then
    -- Someone tries to add/remove stock on a non-stock item: refuse
    if tg_op = 'UPDATE'
       and coalesce(old.track_inventory, true) = false
       and coalesce(new.stock_qty, 0) <> coalesce(old.stock_qty, 0)
       and coalesce(new.stock_qty, 0) <> 0 then
      raise exception 'This item does not track stock (service, bundle or non-stock item).'
        using errcode = 'P0001';
    end if;
    -- New item, or a goods item just turned into a service/bundle: no stock
    new.stock_qty := 0;
  end if;
  return new;
end;
$$;

drop trigger if exists products_block_stock_non_stock on public.products;
create trigger products_block_stock_non_stock
  before insert or update of stock_qty, track_inventory on public.products
  for each row execute function public.block_stock_on_non_stock_items();

-- Check: should return no rows
select name, item_type, is_bundle, track_inventory, stock_qty
from public.products
where coalesce(track_inventory, true) = false and coalesce(stock_qty, 0) <> 0;
