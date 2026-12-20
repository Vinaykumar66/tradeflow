-- ============================================================================
-- 20261220_sales_orders.sql – Phase B (D-42, D-47)
--   • Sales order = invoices row, document_type = 'sales_order'
--   • invoice_items.so_item_id   : an invoice line made from a SO line
--   • invoice_items.invoiced_qty : on SO lines, how much is already invoiced
--   • invoice_items.so_counted   : set when the line is on a real invoice
--     (credit notes copying the link are NOT counted)
--   • SO status: open/draft → 'partial' (part invoiced) → 'converted'
--   • tax_code_id on PO lines and PO costs (change 1)
-- Additive only (R-27). Run on DEV after 20261220_po_texts.sql. Safe twice.
-- ============================================================================
begin;

alter table public.invoice_items
  add column if not exists so_item_id uuid
      references public.invoice_items(id) on delete set null,
  add column if not exists invoiced_qty numeric not null default 0,
  add column if not exists so_counted boolean not null default false;

create index if not exists invoice_items_so_item_idx
  on public.invoice_items (so_item_id) where so_item_id is not null;

alter table public.purchase_order_items
  add column if not exists tax_code_id uuid
      references public.tax_codes(id) on delete set null;
alter table public.purchase_order_costs
  add column if not exists tax_code_id uuid
      references public.tax_codes(id) on delete set null;

-- ── SO status from its line quantities ──────────────────────────────────
create or replace function public.refresh_so_status(p_so uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare v_status text; v_lines int; v_full int; v_any int;
begin
  select status into v_status from invoices
   where id = p_so and document_type = 'sales_order';
  if v_status is null or v_status = 'cancelled' then return; end if;

  select count(*),
         count(*) filter (where invoiced_qty >= quantity),
         count(*) filter (where invoiced_qty > 0)
    into v_lines, v_full, v_any
    from invoice_items where invoice_id = p_so;

  update invoices set
    status = case
      when v_lines > 0 and v_full = v_lines then 'converted'
      when v_any > 0 then 'partial'
      when v_status in ('partial','converted') then 'open'   -- invoice deleted
      else v_status end,
    updated_at = now()
  where id = p_so;
end $$;

-- ── mark invoice lines that count against a SO (parent is a real invoice) ─
create or replace function public.ii_mark_so_lines()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  new.so_counted := new.so_item_id is not null and exists (
    select 1 from invoices i
     where i.id = new.invoice_id and i.document_type = 'invoice');
  return new;
end $$;

drop trigger if exists ii_mark_so_lines on public.invoice_items;
create trigger ii_mark_so_lines
  before insert on public.invoice_items
  for each row execute function public.ii_mark_so_lines();

-- ── invoiced quantity on the SO line ─────────────────────────────────────
create or replace function public.ii_so_invoiced_sync()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_so uuid; v_qty numeric; v_inv numeric;
begin
  if tg_op in ('UPDATE','DELETE') and old.so_counted and old.so_item_id is not null then
    update invoice_items
       set invoiced_qty = greatest(invoiced_qty - old.quantity, 0)
     where id = old.so_item_id
     returning invoice_id into v_so;
    perform refresh_so_status(v_so);
  end if;
  if tg_op in ('INSERT','UPDATE') and new.so_counted and new.so_item_id is not null then
    update invoice_items
       set invoiced_qty = invoiced_qty + new.quantity
     where id = new.so_item_id
     returning invoice_id, quantity, invoiced_qty into v_so, v_qty, v_inv;
    if v_inv > v_qty then
      raise exception 'Invoiced quantity (%) is more than the sales order quantity (%) for %.',
        v_inv, v_qty, new.name;
    end if;
    perform refresh_so_status(v_so);
  end if;
  return null;
end $$;

drop trigger if exists ii_so_invoiced_sync on public.invoice_items;
create trigger ii_so_invoiced_sync
  after insert or update or delete on public.invoice_items
  for each row execute function public.ii_so_invoiced_sync();

commit;

-- CHECK 1: new columns (expect 5 rows)
-- select table_name, column_name from information_schema.columns
--  where column_name in ('so_item_id','invoiced_qty','so_counted','tax_code_id');
-- CHECK 2: any CHECK constraint on invoices.document_type / status?
--  (if a row shows a fixed list without 'sales_order' or 'partial', send it to me)
-- select conname, pg_get_constraintdef(oid) from pg_constraint
--  where conrelid = 'public.invoices'::regclass and contype = 'c';
