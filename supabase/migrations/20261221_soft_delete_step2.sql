-- 20261221_soft_delete_step2.sql
-- R-43 soft delete – STEP 2 of 2 (needs STEP 1 columns).
-- Run on DEV, one statement at a time (top to bottom). Add to the first prod setup (§11).
--
-- What it does
--  • Purchase bills: setting deleted_at takes the stock back out, gives the PO
--    its billed qty back and drops the bill from the vendor balance.
--    Clearing deleted_at (Restore) does the opposite.
--  • Invoices / credit notes / quotations / sales orders: setting deleted_at
--    gives stock back (invoice) or takes it out again (credit note with
--    restock), gives the SO its invoiced qty back and drops the document from
--    the customer balance. Restore does the opposite.
--  • A deleted document can't be changed (restore it first), nor its lines.
--  • Hard delete: refused, except
--      – a draft (invoice, quotation, proforma, estimate, credit note) via
--        delete_draft_invoice() – the app asks first;
--      – a purchase bill with no lines (clean-up after a failed save).
--  • Blocked deletes (clear message): converted documents (R-10), invoices
--    with payments, invoices with credit notes, sales orders already invoiced
--    or ordered on a PO.

-- ─────────────────────────── 1. Balances ignore deleted rows ──────────────

-- 1a. Vendor balance (same as before + "and deleted_at is null")
create or replace function public.recalc_vendor_outstanding()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v uuid;
begin
  foreach v in array array[
      case when tg_op in ('UPDATE', 'DELETE') then old.vendor_id end,
      case when tg_op in ('INSERT', 'UPDATE') then new.vendor_id end] loop
    if v is not null then
      update vendors set outstanding =
          coalesce((select sum(total) from purchase_bills
                     where vendor_id = v and deleted_at is null), 0)  -- R-43
        - coalesce((select sum(amount) from vendor_payments where vendor_id = v), 0)
      where id = v;
    end if;
  end loop;
  return null;
end $function$;

-- 1b. Customer balance (same as before + "and deleted_at is null")
create or replace function public.refresh_customer_outstanding(p_customer_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_owed     bigint;
  v_credited bigint;
begin
  if p_customer_id is null then
    return;
  end if;

  select coalesce(sum(total - coalesce(amount_paid, 0)), 0) into v_owed
    from public.invoices
   where customer_id = p_customer_id
     and document_type = 'invoice'
     and status <> 'cancelled'
     and deleted_at is null;          -- R-43

  select coalesce(sum(total), 0) into v_credited
    from public.invoices
   where customer_id = p_customer_id
     and document_type = 'credit_note'
     and status <> 'cancelled'
     and deleted_at is null;          -- R-43

  update public.customers
     set outstanding = v_owed - v_credited
   where id = p_customer_id;
end;
$function$;

-- ─────────────────────────── 2. Purchase bills ────────────────────────────

-- 2a. A deleted bill can only be restored, not changed
create or replace function public.purchase_bill_soft_delete_guard()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if old.deleted_at is not null and new.deleted_at is not null then
    raise exception 'This bill is deleted. Restore it before changing it.';
  end if;
  return new;
end $function$;

drop trigger if exists purchase_bills_soft_delete_guard on public.purchase_bills;

create trigger purchase_bills_soft_delete_guard
  before update on public.purchase_bills
  for each row execute function public.purchase_bill_soft_delete_guard();

-- 2b. Delete / restore: stock and PO billed qty (same rules as
--     purchase_item_stock_sync and pbi_po_links_sync)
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
    return null;    -- deleted_at did not switch
  end if;
  v_sign := case when new.deleted_at is not null then -1 else 1 end;

  for r in select * from purchase_bill_items where purchase_bill_id = new.id loop
    -- stock (lines received through a PO goods receipt never moved stock here)
    if r.product_id is not null and not coalesce(r.stock_already_received, false) then
      update products set stock_qty = stock_qty + v_sign * r.quantity
       where id = r.product_id;
    end if;
    -- billed qty on the PO line
    if r.po_item_id is not null then
      update purchase_order_items
         set billed_qty = greatest(billed_qty + v_sign * r.quantity, 0)
       where id = r.po_item_id
       returning po_id into v_po;
      perform refresh_po_status(v_po);
    end if;
  end loop;
  return null;      -- vendor balance: recalc_vendor_outstanding (1a) runs on this update
end $function$;

drop trigger if exists purchase_bills_deleted_sync on public.purchase_bills;

create trigger purchase_bills_deleted_sync
  after update of deleted_at on public.purchase_bills
  for each row execute function public.purchase_bill_deleted_sync();

-- 2c. No changes to the lines of a deleted bill
create or replace function public.purchase_bill_items_deleted_guard()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
declare v_bill uuid;
begin
  if tg_op = 'DELETE' then
    v_bill := old.purchase_bill_id;
  else
    v_bill := new.purchase_bill_id;
  end if;
  if exists (select 1 from purchase_bills
              where id = v_bill and deleted_at is not null) then
    raise exception 'This bill is deleted. Restore it before changing it.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $function$;

drop trigger if exists purchase_bill_items_deleted_guard on public.purchase_bill_items;

create trigger purchase_bill_items_deleted_guard
  before insert or update or delete on public.purchase_bill_items
  for each row execute function public.purchase_bill_items_deleted_guard();

-- 2d. No hard delete of a bill that has lines
create or replace function public.purchase_bill_no_hard_delete()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if exists (select 1 from purchase_bill_items where purchase_bill_id = old.id) then
    raise exception 'Purchase bills are not removed for good. Use Delete – the bill moves to Deleted.';
  end if;
  return old;
end $function$;

drop trigger if exists purchase_bills_no_hard_delete on public.purchase_bills;

create trigger purchase_bills_no_hard_delete
  before delete on public.purchase_bills
  for each row execute function public.purchase_bill_no_hard_delete();

-- ─────────────────────────── 3. Invoices (all document types) ─────────────

-- 3a. Checks when deleting + a deleted document can only be restored
create or replace function public.invoice_soft_delete_guard()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if old.deleted_at is not null and new.deleted_at is not null then
    raise exception 'This document is deleted. Restore it before changing it.';
  end if;

  if old.deleted_at is null and new.deleted_at is not null then
    -- R-10: converted quotations / KOTs, fully invoiced sales orders
    if old.status = 'converted' then
      raise exception 'This document was converted or invoiced, so it cannot be deleted.';
    end if;
    if coalesce(old.amount_paid, 0) > 0 then
      raise exception 'This invoice has payments recorded, so it cannot be deleted.';
    end if;
    if exists (select 1 from invoices c
                where c.original_invoice_id = old.id
                  and c.document_type = 'credit_note'
                  and c.status <> 'cancelled'
                  and c.deleted_at is null) then
      raise exception 'This invoice has credit notes. Delete the credit notes first.';
    end if;
    if old.document_type = 'sales_order' then
      if exists (select 1 from invoice_items
                  where invoice_id = old.id and coalesce(invoiced_qty, 0) > 0) then
        raise exception 'This sales order is (part) invoiced. Delete its invoices first.';
      end if;
      if exists (select 1
                   from purchase_order_items poi
                   join invoice_items ii on ii.id = poi.so_item_id
                   join purchase_orders po on po.id = poi.po_id
                  where ii.invoice_id = old.id
                    and po.deleted_at is null
                    and po.status <> 'cancelled') then
        raise exception 'Purchase orders were made from this sales order. Cancel or delete them first.';
      end if;
    end if;
  end if;
  return new;
end $function$;

drop trigger if exists invoices_soft_delete_guard on public.invoices;

create trigger invoices_soft_delete_guard
  before update on public.invoices
  for each row execute function public.invoice_soft_delete_guard();

-- 3b. Delete / restore: stock and SO invoiced qty (same rules as
--     apply/reverse_invoice_stock_movement and ii_so_invoiced_sync)
create or replace function public.invoice_deleted_sync()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_sign numeric;   -- -1 = deleted, +1 = restored
  r      record;
  v_so   uuid;
  v_qty  numeric;
  v_inv  numeric;
begin
  if (old.deleted_at is null) = (new.deleted_at is null) then
    return null;
  end if;
  v_sign := case when new.deleted_at is not null then -1 else 1 end;

  for r in select * from invoice_items where invoice_id = new.id loop
    if r.product_id is not null then
      if new.document_type = 'invoice' then
        -- the sale took stock out: delete puts it back, restore takes it again
        update products set stock_qty = stock_qty - v_sign * r.quantity
         where id = r.product_id and track_inventory = true;
      elsif new.document_type = 'credit_note' and coalesce(new.restock_items, true) then
        -- the return added stock: delete takes it out, restore adds it again
        update products set stock_qty = stock_qty + v_sign * r.quantity
         where id = r.product_id and track_inventory = true;
      end if;
    end if;

    if coalesce(r.so_counted, false) and r.so_item_id is not null then
      update invoice_items
         set invoiced_qty = greatest(coalesce(invoiced_qty, 0) + v_sign * r.quantity, 0)
       where id = r.so_item_id
       returning invoice_id, quantity, invoiced_qty into v_so, v_qty, v_inv;
      if v_sign > 0 and v_inv > v_qty then
        raise exception 'Invoiced quantity (%) is more than the sales order quantity (%) for %.',
          v_inv, v_qty, r.name;
      end if;
      perform refresh_so_status(v_so);
    end if;
  end loop;
  return null;      -- customer balance: recalc_customer_outstanding runs on this update
end $function$;

drop trigger if exists invoices_deleted_sync on public.invoices;

create trigger invoices_deleted_sync
  after update of deleted_at on public.invoices
  for each row execute function public.invoice_deleted_sync();

-- 3c. No changes to the lines of a deleted document
create or replace function public.invoice_items_deleted_guard()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
declare v_inv uuid;
begin
  if tg_op = 'DELETE' then
    v_inv := old.invoice_id;
  else
    v_inv := new.invoice_id;
  end if;
  if exists (select 1 from invoices
              where id = v_inv and deleted_at is not null) then
    raise exception 'This document is deleted. Restore it before changing it.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $function$;

drop trigger if exists invoice_items_deleted_guard on public.invoice_items;

create trigger invoice_items_deleted_guard
  before insert or update or delete on public.invoice_items
  for each row execute function public.invoice_items_deleted_guard();

-- 3d. Hard delete only for drafts (not sales orders / KOTs)
create or replace function public.invoice_no_hard_delete()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if old.status <> 'draft' or old.document_type in ('sales_order', 'kot') then
    raise exception 'Documents are not removed for good. Use Delete – it moves to Deleted.';
  end if;
  return old;
end $function$;

drop trigger if exists invoices_no_hard_delete on public.invoices;

create trigger invoices_no_hard_delete
  before delete on public.invoices
  for each row execute function public.invoice_no_hard_delete();

-- 3e. Remove a draft for good. Lines go first, so the stock triggers still
--     see the document type and give the stock back.
--     SECURITY INVOKER: the normal table rules (RLS) apply.
create or replace function public.delete_draft_invoice(p_invoice_id uuid)
 returns void
 language plpgsql
 set search_path to 'public'
as $function$
declare v_status text; v_type text;
begin
  select status, document_type into v_status, v_type
    from invoices where id = p_invoice_id for update;
  if v_status is null then
    raise exception 'Document not found.';
  end if;
  if v_status <> 'draft' or v_type in ('sales_order', 'kot') then
    raise exception 'Only drafts can be removed for good. Use Delete – it moves to Deleted.';
  end if;
  delete from invoice_items where invoice_id = p_invoice_id;
  delete from invoices where id = p_invoice_id;
end $function$;

notify pgrst, 'reload schema';

-- ─────────────────────────── CHECK (must show 8 rows) ─────────────────────
select event_object_table as tbl, trigger_name, action_timing,
       string_agg(event_manipulation, ',') as events
from information_schema.triggers
where event_object_schema = 'public'
  and trigger_name in ('purchase_bills_soft_delete_guard', 'purchase_bills_deleted_sync',
    'purchase_bill_items_deleted_guard', 'purchase_bills_no_hard_delete',
    'invoices_soft_delete_guard', 'invoices_deleted_sync',
    'invoice_items_deleted_guard', 'invoices_no_hard_delete')
group by 1, 2, 3
order by 1, 2;
