-- 20261224_bundle_receipts.sql
-- D-62: bundles on purchase orders. Run on DEV (one statement).
-- Add to the first prod setup (§11). Needs 20261222_moving_average_cost.sql.
--
-- A bundle holds no stock (R-36). When stock of a bundle is received
-- (goods receipt on a PO, purchase bill without a PO) or taken back
-- (receipt reversed, bill edited / deleted / restored), the quantity goes to
-- its ITEMS instead:
--   item qty  = bundle qty × item qty in the bundle
--   item cost = bundle unit price split over the items by their share of
--               the items' SELLING value (selling price × item qty ÷ Σ),
--               free items included; no selling prices → split by quantity.
--               Selling prices (not costs) are used because a receipt
--               changes the costs, and a reversal must take back exactly
--               what the receipt added.
-- so the moving average (D-61) of every item stays right; the bundle's own
-- cost then follows from its items (refresh_bundle_cost).
-- Note: a reversal uses the bundle's items as they are at that moment.
-- Same function as 20261222_moving_average_cost.sql + the bundle part.

create or replace function public.apply_stock_receipt(
    p_product uuid, p_qty numeric, p_unit_cost numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_stock numeric; v_cost numeric; v_track boolean; v_new numeric;
  v_bundle boolean; v_weight numeric; v_qty_sum numeric; r record;
begin
  if p_product is null or coalesce(p_qty, 0) = 0 then
    return;
  end if;
  select stock_qty, cost_price, track_inventory, is_bundle
    into v_stock, v_cost, v_track, v_bundle
    from products where id = p_product for update;
  if not found then
    return;
  end if;

  -- NEW (D-62): a bundle passes the quantity and cost on to its items
  if coalesce(v_bundle, false) then
    select sum(coalesce(c.selling_price, 0) * pc.qty), sum(pc.qty)
      into v_weight, v_qty_sum
      from product_components pc
      join products c on c.id = pc.component_product_id
     where pc.bundle_product_id = p_product;
    if coalesce(v_qty_sum, 0) > 0 then
      for r in select pc.component_product_id as item, pc.qty,
                      coalesce(c.selling_price, 0) as cost
                 from product_components pc
                 join products c on c.id = pc.component_product_id
                where pc.bundle_product_id = p_product loop
        perform apply_stock_receipt(
          r.item,
          p_qty * r.qty,
          case when p_unit_cost is null or r.qty = 0 then null
               when coalesce(v_weight, 0) > 0
                 then p_unit_cost * (r.cost * r.qty / v_weight) / r.qty
               else p_unit_cost * (r.qty / v_qty_sum) / r.qty end);
      end loop;
      return;
    end if;
    -- a bundle without items: nothing to receive (stock stays 0, R-36)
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
      v_new := (v_stock * v_cost + p_qty * p_unit_cost) / (v_stock + p_qty);
      if v_new < 0 then
        v_new := v_cost;
      end if;
    end if;
  end if;

  update products
     set stock_qty  = stock_qty + p_qty,
         cost_price = round(v_new)
   where id = p_product;
end $function$;
