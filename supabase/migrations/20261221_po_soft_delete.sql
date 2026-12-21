-- ============================================================================
-- 20261221_po_soft_delete.sql – documents are never removed (request 3)
--   • purchase_orders.deleted_at / deleted_by : "Delete" in the app only
--     marks the PO; it shows in the Deleted section and can be restored
--   • a PO can be marked deleted only when it is draft or cancelled
--   • a real DELETE of a PO row is refused unless it was marked deleted first
--     (the app never does this)
--   • a deleted PO cannot change status or lines
--   • goods receipts are still removed for real when reversed (as asked)
-- Additive only (R-27). Run on DEV after 20261220_dashboard_layouts.sql.
-- Safe to run twice.
-- ============================================================================
begin;

alter table public.purchase_orders
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by uuid;

-- ↓↓ [kept from before] old guard (20261219_purchase_orders.sql)
-- if tg_op = 'DELETE' then
--   if old.status not in ('draft','cancelled') then
--     raise exception 'Only draft or cancelled purchase orders can be deleted.';
--   end if;
--   return old;
-- end if;
-- if new.status in ('draft','cancelled') and old.status not in ('draft','cancelled') then
--   … (received / billed check) …
-- end if;
-- return new;
-- ↑↑ [kept from before] end
create or replace function public.po_header_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_moved boolean;
begin
  if tg_op = 'DELETE' then
    -- documents stay; only a PO already marked deleted may be removed
    if old.deleted_at is null then
      raise exception 'Purchase orders are not deleted from the database. Use Delete in the app – it moves the PO to the Deleted section.';
    end if;
    return old;
  end if;

  -- marking deleted: only drafts and cancelled POs
  if new.deleted_at is not null and old.deleted_at is null
     and old.status not in ('draft','cancelled') then
    raise exception 'Only draft or cancelled purchase orders can be deleted. Cancel or close it first.';
  end if;

  -- a deleted PO keeps its status until it is restored
  if old.deleted_at is not null and new.deleted_at is not null
     and new.status is distinct from old.status then
    raise exception 'This purchase order is deleted. Restore it first.';
  end if;

  if new.status in ('draft','cancelled') and old.status not in ('draft','cancelled') then
    select exists (select 1 from purchase_order_items
                    where po_id = old.id and (received_qty > 0 or billed_qty > 0))
      into v_moved;
    if v_moved then
      raise exception 'Goods were already received or billed on this PO. Close it instead.';
    end if;
  end if;
  return new;
end $$;

-- lines and charges of a deleted PO are locked too (same as released)
create or replace function public.po_items_lock_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_status text; v_deleted timestamptz;
begin
  select status, deleted_at into v_status, v_deleted from purchase_orders
   where id = coalesce(new.po_id, old.po_id);
  if v_status is null or (v_status = 'draft' and v_deleted is null) then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE'
     and new.product_id    is not distinct from old.product_id
     and new.quantity      = old.quantity
     and new.unit_price    = old.unit_price
     and new.discount_pct  = old.discount_pct
     and new.tax_rate      = old.tax_rate
     and new.account_type  = old.account_type
     and new.gl_account_id is not distinct from old.gl_account_id
     and new.itc_eligible  = old.itc_eligible then
    return new;   -- only the received / billed quantities changed
  end if;
  raise exception 'This purchase order is released or deleted. Its lines cannot be changed.';
end $$;

commit;

-- CHECK: select count(*) from public.purchase_orders where deleted_at is not null;  -- 0
