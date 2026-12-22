-- 20261222_po_draft_delete.sql
-- D-60 for purchase orders. Run on DEV (one statement). Add to the first prod setup (§11).
--  • a DRAFT PO may be removed for good (the app asks first)
--  • any other PO is only marked deleted – refused when goods were
--    received or billed on it (reverse the receipts / delete the bills first)
-- Same function as before; changed parts are marked CHANGED.

create or replace function public.po_header_guard()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_moved boolean;
begin
  if tg_op = 'DELETE' then
    -- CHANGED: a draft may be removed; anything else only when already marked deleted
    -- [before] if old.deleted_at is null then raise …
    if old.deleted_at is null and old.status <> 'draft' then
      raise exception 'Only draft purchase orders are removed for good. Use Delete in the app – it moves the PO to the Deleted section.';
    end if;
    return old;
  end if;

  -- CHANGED: marking deleted is allowed for every status, unless goods were
  -- received or billed
  -- [before] only drafts and cancelled POs:
  -- if new.deleted_at is not null and old.deleted_at is null
  --    and old.status not in ('draft','cancelled') then raise …
  if new.deleted_at is not null and old.deleted_at is null then
    if exists (select 1 from purchase_order_items
                where po_id = old.id and (received_qty > 0 or billed_qty > 0)) then
      raise exception 'Goods were received or billed on this PO. Reverse the receipts and delete the bills first.';
    end if;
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
end $function$;
