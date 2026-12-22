-- 20261222_moving_average_cost.sql
-- Moving average price (like SAP MM "V" price) for products.cost_price,
-- and bundle cost = sum of its items' costs. Run on DEV, one statement at a
-- time (top to bottom). Add to the first prod setup (§11).
--
-- Rules
--  • Every stock receipt changes the item's cost price:
--      new cost = (stock × cost + qty × receipt price) / (stock + qty)
--    stock 0 or below before the receipt → new cost = receipt price.
--  • Receipt price (per unit, paise):
--      – goods receipt on a PO: PO line price after line discount;
--        + GST when the line's ITC is not claimable (D-46)
--      – purchase bill without a PO: line total minus GST (GST kept in the
--        cost when ITC is not claimable)
--  • A reversal (receipt reversed, bill edited / deleted / restored) takes the
--    same value back out; if no stock would remain, the cost stays as it is.
--  • Sales never change the cost. Only items that track stock get a new cost.
--  • A bill made from a PO does not change cost again (stock came at receipt).
--  • Bundles: cost price = Σ (item cost × item qty), free items included,
--    recalculated whenever an item's cost or the bundle's item list changes.
--    No bundle discount on cost (the discount is for customer invoices only).
-- Not done (like SAP's invoice price difference): a bill price that differs
-- from the PO price does not correct the cost afterwards.

-- 1. One place that adds/removes stock and updates the moving average
create or replace function public.apply_stock_receipt(
    p_product uuid, p_qty numeric, p_unit_cost numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_stock numeric; v_cost numeric; v_track boolean; v_new numeric;
begin
  if p_product is null or coalesce(p_qty, 0) = 0 then
    return;
  end if;
  select stock_qty, cost_price, track_inventory
    into v_stock, v_cost, v_track
    from products where id = p_product for update;
  if not found then
    return;
  end if;
  v_stock := coalesce(v_stock, 0);
  v_cost  := coalesce(v_cost, 0);
  v_new   := v_cost;

  if coalesce(v_track, true) and p_unit_cost is not null then
    if p_qty > 0 then
      if v_stock <= 0 then
        v_new := p_unit_cost;
      else
        v_new := (v_stock * v_cost + p_qty * p_unit_cost) / (v_stock + p_qty);
      end if;
    elsif v_stock + p_qty > 0 then
      -- reversal: take the same value back out
      v_new := (v_stock * v_cost + p_qty * p_unit_cost) / (v_stock + p_qty);
      if v_new < 0 then
        v_new := v_cost;
      end if;
    end if;
  end if;

  -- stock moves as before (non-stock items are kept at 0 by
  -- products_block_stock_non_stock, R-36)
  update products
     set stock_qty  = stock_qty + p_qty,
         cost_price = round(v_new)
   where id = p_product;
end $function$;

-- 2. Unit price of a purchase bill line for the cost (paise)
create or replace function public.purchase_line_unit_cost(
    p_line_total bigint, p_tax bigint, p_qty numeric, p_itc boolean)
 returns numeric
 language sql
 immutable
as $function$
  select case when coalesce(p_qty, 0) = 0 then null
              else (coalesce(p_line_total, 0)
                    - case when coalesce(p_itc, true) then coalesce(p_tax, 0) else 0 end)
                   / p_qty end;
$function$;

-- 3. Purchase bill lines (bill without a PO) – same as before, via apply_stock_receipt
create or replace function public.purchase_item_stock_sync()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.product_id is not null
     and not coalesce(old.stock_already_received, false) then
    -- [before] update products set stock_qty = stock_qty - old.quantity where id = old.product_id;
    perform apply_stock_receipt(old.product_id, -old.quantity,
      purchase_line_unit_cost(old.line_total,
        coalesce(old.cgst_amount,0) + coalesce(old.sgst_amount,0)
        + coalesce(old.igst_amount,0) + coalesce(old.ugst_amount,0),
        old.quantity, old.itc_eligible));
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.product_id is not null
     and not coalesce(new.stock_already_received, false) then
    -- [before] update products set stock_qty = stock_qty + new.quantity where id = new.product_id;
    perform apply_stock_receipt(new.product_id, new.quantity,
      purchase_line_unit_cost(new.line_total,
        coalesce(new.cgst_amount,0) + coalesce(new.sgst_amount,0)
        + coalesce(new.igst_amount,0) + coalesce(new.ugst_amount,0),
        new.quantity, new.itc_eligible));
  end if;
  return null;
end $function$;

-- 4. Goods receipt lines – same as before, via apply_stock_receipt
create or replace function public.grn_item_sync()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_acct text; v_po uuid; v_status text; v_qty numeric; v_rcv numeric;
  v_cost numeric;
begin
  -- take back the old quantity (delete = receipt reversed)
  if tg_op in ('UPDATE','DELETE') then
    select account_type, po_id,
           unit_price * (1 - coalesce(discount_pct, 0) / 100)
             * case when coalesce(itc_eligible, true) then 1
                    else 1 + coalesce(tax_rate, 0) / 100 end
      into v_acct, v_po, v_cost
      from purchase_order_items where id = old.po_item_id;
    update purchase_order_items
       set received_qty = greatest(received_qty - old.quantity, 0)
     where id = old.po_item_id;
    if old.product_id is not null and v_acct in ('stock','sales_order') then
      -- [before] update products set stock_qty = stock_qty - old.quantity where id = old.product_id;
      perform apply_stock_receipt(old.product_id, -old.quantity, v_cost);
    end if;
    perform refresh_po_status(v_po);
  end if;

  -- add the new quantity
  if tg_op in ('INSERT','UPDATE') then
    select i.account_type, i.po_id, i.quantity, o.status,
           i.unit_price * (1 - coalesce(i.discount_pct, 0) / 100)
             * case when coalesce(i.itc_eligible, true) then 1
                    else 1 + coalesce(i.tax_rate, 0) / 100 end
      into v_acct, v_po, v_qty, v_status, v_cost
      from purchase_order_items i join purchase_orders o on o.id = i.po_id
     where i.id = new.po_item_id;
    if v_status not in ('released','partially_received','received') then
      raise exception 'Release the purchase order before receiving goods.';
    end if;
    update purchase_order_items
       set received_qty = received_qty + new.quantity
     where id = new.po_item_id
     returning received_qty into v_rcv;
    if v_rcv > v_qty then
      raise exception 'Received quantity (%) is more than ordered (%) for %.',
        v_rcv, v_qty, coalesce(new.name, 'a line');
    end if;
    -- non-stock items (services, bundles) stay at 0: products_block_stock_non_stock (R-36)
    if new.product_id is not null and v_acct in ('stock','sales_order') then
      -- [before] update products set stock_qty = stock_qty + new.quantity where id = new.product_id;
      perform apply_stock_receipt(new.product_id, new.quantity, v_cost);
    end if;
    perform refresh_po_status(v_po);
  end if;
  return null;
end $function$;

-- 5. Deleting / restoring a purchase bill (R-43) – same as before, via apply_stock_receipt
create or replace function public.purchase_bill_deleted_sync()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_sign numeric;   -- -1 = deleted (take back), +1 = restored (add again)
  r      record;
  v_po   uuid;
begin
  if (old.deleted_at is null) = (new.deleted_at is null) then
    return null;
  end if;
  v_sign := case when new.deleted_at is not null then -1 else 1 end;

  for r in select * from purchase_bill_items where purchase_bill_id = new.id loop
    if r.product_id is not null and not coalesce(r.stock_already_received, false) then
      -- [before] update products set stock_qty = stock_qty + v_sign * r.quantity where id = r.product_id;
      perform apply_stock_receipt(r.product_id, v_sign * r.quantity,
        purchase_line_unit_cost(r.line_total,
          coalesce(r.cgst_amount,0) + coalesce(r.sgst_amount,0)
          + coalesce(r.igst_amount,0) + coalesce(r.ugst_amount,0),
          r.quantity, r.itc_eligible));
    end if;
    if r.po_item_id is not null then
      update purchase_order_items
         set billed_qty = greatest(billed_qty + v_sign * r.quantity, 0)
       where id = r.po_item_id
       returning po_id into v_po;
      perform refresh_po_status(v_po);
    end if;
  end loop;
  return null;
end $function$;

-- 6. Bundle cost = Σ (item cost × item qty)
create or replace function public.refresh_bundle_cost(p_bundle uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  update products b
     set cost_price = coalesce(
           (select round(sum(c.cost_price * pc.qty))
              from product_components pc
              join products c on c.id = pc.component_product_id
             where pc.bundle_product_id = p_bundle),
           b.cost_price)
   where b.id = p_bundle and b.is_bundle;
end $function$;

-- 6a. An item's cost changed → its bundles
create or replace function public.products_cost_to_bundles()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_bundle uuid;
begin
  if new.is_bundle then
    return null;              -- a bundle is never an item of another bundle
  end if;
  for v_bundle in select distinct bundle_product_id from product_components
                   where component_product_id = new.id loop
    perform refresh_bundle_cost(v_bundle);
  end loop;
  return null;
end $function$;

drop trigger if exists products_cost_to_bundles on public.products;

create trigger products_cost_to_bundles
  after update of cost_price on public.products
  for each row
  when (old.cost_price is distinct from new.cost_price)
  execute function public.products_cost_to_bundles();

-- 6b. The bundle's item list changed
create or replace function public.product_components_cost_sync()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform refresh_bundle_cost(old.bundle_product_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform refresh_bundle_cost(new.bundle_product_id);
  end if;
  return null;
end $function$;

drop trigger if exists product_components_cost_sync on public.product_components;

create trigger product_components_cost_sync
  after insert or update or delete on public.product_components
  for each row execute function public.product_components_cost_sync();

-- 7. Set today's bundle costs once (shows one row per bundle)
select id, name, cost_price as old_cost,
       (select round(sum(c.cost_price * pc.qty))
          from product_components pc join products c on c.id = pc.component_product_id
         where pc.bundle_product_id = p.id) as new_cost
from products p where p.is_bundle;

update products p
   set cost_price = coalesce(
         (select round(sum(c.cost_price * pc.qty))
            from product_components pc join products c on c.id = pc.component_product_id
           where pc.bundle_product_id = p.id),
         p.cost_price)
 where p.is_bundle;

-- CHECK (must show 3 rows)
select event_object_table as tbl, trigger_name
from information_schema.triggers
where event_object_schema = 'public'
  and trigger_name in ('products_cost_to_bundles', 'product_components_cost_sync',
                       'purchase_item_stock_sync')
group by 1, 2
order by 1, 2;
