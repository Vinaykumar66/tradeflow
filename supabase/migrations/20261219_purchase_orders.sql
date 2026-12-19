-- ============================================================================
-- 20261219_purchase_orders.sql  –  Phase A of the PO / Sales Order module
-- D-42 … D-48 in TradeFlow_Object_Repository.md
--
--   • gl_accounts                       (D-44)  simple chart of accounts
--   • purchase_orders / _items / _costs (ME21N-style PO, costing per GL)
--   • goods_receipts / _items           (D-43)  stock goes up at receipt
--   • purchase_bills.purchase_order_id  "flip to bill"
--   • purchase_bill_items: po_item_id, po_cost_id, itc_eligible,
--     gl_account_id, stock_already_received
--   • purchase_item_stock_sync now skips lines whose stock came from a
--     goods receipt (old body kept below as a comment)
--   • update_purchase_bill keeps the PO links when a bill is edited
--   • non-deductible ITC totals on purchase_bills (D-46)
--
-- Additive only (R-27). Run on DEV in the SQL editor. Safe to run twice.
-- Add to the first prod setup list (§11) after 20261219_bundle_tax_method.sql
-- ============================================================================

begin;

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. GL ACCOUNTS (D-44)
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists public.gl_accounts (
  id            uuid primary key default gen_random_uuid(),
  business_id   uuid not null references public.businesses(id) on delete cascade,
  code          varchar(15) not null,           -- e.g. 5100, FREIGHT-IN
  name          text not null,                  -- e.g. Freight inward
  account_type  text not null default 'expense',
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  constraint gl_accounts_type_chk
    check (account_type in ('expense','asset','income','liability','equity')),
  constraint gl_accounts_code_format_chk
    check (code ~ '^[A-Z0-9]+([-/][A-Z0-9]+)*$'),
  constraint gl_accounts_business_code_key unique (business_id, code)
);

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. PURCHASE ORDER HEADER
-- status         = receiving progress
-- billing_status = billing progress (partial allowed, D-45)
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists public.purchase_orders (
  id              uuid primary key default gen_random_uuid(),
  business_id     uuid not null references public.businesses(id) on delete cascade,
  po_number       text not null,                 -- built in Dart (R-19)
  period_key      text,
  vendor_id       uuid not null references public.vendors(id),
  vendor_name     text,                          -- snapshots (R-08 style)
  vendor_state    text,
  so_id           uuid references public.invoices(id) on delete set null, -- Phase B
  status          text not null default 'draft',
  billing_status  text not null default 'not_billed',
  po_date         date not null default current_date,
  delivery_date   date,
  ship_to         text,
  payment_terms   text,
  reference       text,                          -- vendor quotation no. etc.
  notes           text,
  terms           text,
  subtotal        bigint not null default 0,     -- paise (R-01), items taxable
  costs_total     bigint not null default 0,     -- paise, costs taxable
  cgst_total      bigint not null default 0,
  sgst_total      bigint not null default 0,
  igst_total      bigint not null default 0,
  ugst_total      bigint not null default 0,
  itc_blocked_tax bigint not null default 0,     -- non-deductible tax (D-46)
  total           bigint not null default 0,
  released_at     timestamptz,
  released_by     uuid,
  created_by      uuid default auth.uid(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint purchase_orders_status_chk check (status in
    ('draft','released','partially_received','received','closed','cancelled')),
  constraint purchase_orders_billing_chk check (billing_status in
    ('not_billed','partially_billed','billed')),
  constraint purchase_orders_business_number_key unique (business_id, po_number)
);
create index if not exists purchase_orders_business_date_idx
  on public.purchase_orders (business_id, po_date desc);

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. PURCHASE ORDER LINES
-- account_type: stock (goes to inventory at receipt)
--               gl    (expense/asset GL account, no stock)
--               sales_order (bought for a customer order – Phase B; adds stock
--                     at receipt so the SO invoice can take it out again)
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists public.purchase_order_items (
  id             uuid primary key default gen_random_uuid(),
  business_id    uuid not null references public.businesses(id) on delete cascade,
  po_id          uuid not null references public.purchase_orders(id) on delete cascade,
  line_no        integer not null default 1,
  product_id     uuid references public.products(id) on delete set null,
  name           text not null,
  description    text,
  hsn_sac_code   text,
  unit           text,
  quantity       numeric not null,
  unit_price     bigint  not null default 0,     -- paise, before discount, excl. tax
  discount_pct   numeric not null default 0,
  tax_rate       numeric not null default 0,
  cgst_amount    bigint  not null default 0,
  sgst_amount    bigint  not null default 0,
  igst_amount    bigint  not null default 0,
  ugst_amount    bigint  not null default 0,
  line_total     bigint  not null default 0,     -- incl. tax
  account_type   text    not null default 'stock',
  gl_account_id  uuid references public.gl_accounts(id) on delete set null,
  so_item_id     uuid references public.invoice_items(id) on delete set null, -- Phase B
  itc_eligible   boolean not null default true,  -- D-46
  delivery_date  date,
  received_qty   numeric not null default 0,     -- kept by triggers (D-45)
  billed_qty     numeric not null default 0,     -- kept by triggers (D-45)
  constraint poi_qty_chk     check (quantity > 0),
  constraint poi_disc_chk    check (discount_pct >= 0 and discount_pct <= 100),
  constraint poi_account_chk check (account_type in ('stock','gl','sales_order')),
  constraint poi_gl_needed_chk check (account_type <> 'gl' or gl_account_id is not null)
);
create index if not exists purchase_order_items_po_idx on public.purchase_order_items (po_id);

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. PURCHASE ORDER COSTS (freight, packing, insurance … like ME21N conditions)
-- Each cost goes to a GL account, or is spread over the items (landed cost).
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists public.purchase_order_costs (
  id                uuid primary key default gen_random_uuid(),
  business_id       uuid not null references public.businesses(id) on delete cascade,
  po_id             uuid not null references public.purchase_orders(id) on delete cascade,
  cost_type         text not null default 'freight',
  name              text not null,
  amount            bigint  not null default 0,  -- paise, excl. tax
  tax_rate          numeric not null default 0,
  cgst_amount       bigint  not null default 0,
  sgst_amount       bigint  not null default 0,
  igst_amount       bigint  not null default 0,
  ugst_amount       bigint  not null default 0,
  line_total        bigint  not null default 0,
  gl_account_id     uuid references public.gl_accounts(id) on delete set null,
  allocate_to_items boolean not null default false,
  itc_eligible      boolean not null default true,
  constraint poc_type_chk check (cost_type in
    ('freight','packing','insurance','loading','customs','other')),
  constraint poc_target_chk check (allocate_to_items or gl_account_id is not null)
);
create index if not exists purchase_order_costs_po_idx on public.purchase_order_costs (po_id);

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. GOODS RECEIPTS (D-43)
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists public.goods_receipts (
  id             uuid primary key default gen_random_uuid(),
  business_id    uuid not null references public.businesses(id) on delete cascade,
  po_id          uuid not null references public.purchase_orders(id) on delete cascade,
  grn_number     text not null,
  period_key     text,
  receipt_date   date not null default current_date,
  vendor_id      uuid references public.vendors(id),
  delivery_note  text,                           -- vendor's delivery challan no.
  notes          text,
  created_by     uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  constraint goods_receipts_business_number_key unique (business_id, grn_number)
);

create table if not exists public.goods_receipt_items (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null references public.businesses(id) on delete cascade,
  grn_id       uuid not null references public.goods_receipts(id) on delete cascade,
  po_item_id   uuid not null references public.purchase_order_items(id),
  product_id   uuid references public.products(id) on delete set null,
  name         text,
  quantity     numeric not null,
  constraint gri_qty_chk check (quantity > 0)
);
create index if not exists goods_receipt_items_grn_idx on public.goods_receipt_items (grn_id);
create index if not exists goods_receipt_items_poi_idx on public.goods_receipt_items (po_item_id);

-- ─────────────────────────────────────────────────────────────────────────────
-- 6. NEW COLUMNS ON EXISTING PURCHASE TABLES
-- ─────────────────────────────────────────────────────────────────────────────
alter table public.purchase_bills
  add column if not exists purchase_order_id uuid
      references public.purchase_orders(id) on delete set null,
  add column if not exists itc_blocked_cgst bigint not null default 0,
  add column if not exists itc_blocked_sgst bigint not null default 0,
  add column if not exists itc_blocked_igst bigint not null default 0,
  add column if not exists itc_blocked_ugst bigint not null default 0;

alter table public.purchase_bill_items
  add column if not exists po_item_id uuid
      references public.purchase_order_items(id) on delete set null,
  add column if not exists po_cost_id uuid
      references public.purchase_order_costs(id) on delete set null,
  add column if not exists itc_eligible boolean not null default true,
  add column if not exists gl_account_id uuid
      references public.gl_accounts(id) on delete set null,
  add column if not exists stock_already_received boolean not null default false;

-- ─────────────────────────────────────────────────────────────────────────────
-- 7. RLS – standard member policy (same as customers, §5) on every new table
-- ─────────────────────────────────────────────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['gl_accounts','purchase_orders','purchase_order_items',
                           'purchase_order_costs','goods_receipts','goods_receipt_items'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_member_all', t);
    execute format($p$
      create policy %I on public.%I for all
      using (business_id in (select bm.business_id from public.business_members bm
                             where bm.uid = auth.uid() and bm.is_active = true))
      with check (business_id in (select bm.business_id from public.business_members bm
                                  where bm.uid = auth.uid() and bm.is_active = true))
    $p$, t || '_member_all', t);
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 8. PO STATUS – worked out from the line quantities
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function public.refresh_po_status(p_po uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare
  v_status text;
  v_lines int; v_full_rcv int; v_any_rcv int; v_full_bill int; v_any_bill int;
begin
  select status into v_status from purchase_orders where id = p_po;
  if v_status is null then return; end if;

  select count(*),
         count(*) filter (where received_qty >= quantity),
         count(*) filter (where received_qty > 0),
         count(*) filter (where billed_qty >= quantity),
         count(*) filter (where billed_qty > 0)
    into v_lines, v_full_rcv, v_any_rcv, v_full_bill, v_any_bill
    from purchase_order_items where po_id = p_po;

  update purchase_orders set
    status = case
      when v_status in ('draft','cancelled','closed') then v_status  -- set by the user only
      when v_lines > 0 and v_full_rcv = v_lines then 'received'
      when v_any_rcv > 0 then 'partially_received'
      else 'released' end,
    billing_status = case
      when v_lines > 0 and v_full_bill = v_lines then 'billed'
      when v_any_bill > 0 then 'partially_billed'
      else 'not_billed' end,
    updated_at = now()
  where id = p_po;
end $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 9. LOCKS (D-48): a released PO cannot change its lines or costs.
--    Only received_qty / billed_qty may change (done by the triggers).
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function public.po_items_lock_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_status text;
begin
  select status into v_status from purchase_orders
   where id = coalesce(new.po_id, old.po_id);
  -- draft (or the PO itself is being deleted) → anything goes
  if v_status is null or v_status = 'draft' then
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
  raise exception 'This purchase order is released. Set it back to draft to change its lines.';
end $$;

drop trigger if exists po_items_lock_guard on public.purchase_order_items;
create trigger po_items_lock_guard
  before insert or update or delete on public.purchase_order_items
  for each row execute function public.po_items_lock_guard();

create or replace function public.po_costs_lock_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_status text;
begin
  select status into v_status from purchase_orders
   where id = coalesce(new.po_id, old.po_id);
  if v_status is null or v_status = 'draft' then
    return coalesce(new, old);
  end if;
  raise exception 'This purchase order is released. Set it back to draft to change its costs.';
end $$;

drop trigger if exists po_costs_lock_guard on public.purchase_order_costs;
create trigger po_costs_lock_guard
  before insert or update or delete on public.purchase_order_costs
  for each row execute function public.po_costs_lock_guard();

-- Header: back to draft / cancel only when nothing was received or billed;
-- delete only drafts and cancelled POs.
create or replace function public.po_header_guard()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_moved boolean;
begin
  if tg_op = 'DELETE' then
    if old.status not in ('draft','cancelled') then
      raise exception 'Only draft or cancelled purchase orders can be deleted.';
    end if;
    return old;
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

drop trigger if exists po_header_guard on public.purchase_orders;
create trigger po_header_guard
  before update or delete on public.purchase_orders
  for each row execute function public.po_header_guard();

-- ─────────────────────────────────────────────────────────────────────────────
-- 10. GOODS RECEIPT → stock + received_qty (D-43, R-11 both directions)
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function public.grn_item_sync()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare
  v_acct text; v_po uuid; v_status text; v_qty numeric; v_rcv numeric;
begin
  -- take back the old quantity (delete = receipt reversed)
  if tg_op in ('UPDATE','DELETE') then
    select account_type, po_id into v_acct, v_po
      from purchase_order_items where id = old.po_item_id;
    update purchase_order_items
       set received_qty = greatest(received_qty - old.quantity, 0)
     where id = old.po_item_id;
    if old.product_id is not null and v_acct in ('stock','sales_order') then
      update products set stock_qty = stock_qty - old.quantity
       where id = old.product_id;
    end if;
    perform refresh_po_status(v_po);
  end if;

  -- add the new quantity
  if tg_op in ('INSERT','UPDATE') then
    select i.account_type, i.po_id, i.quantity, o.status
      into v_acct, v_po, v_qty, v_status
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
      update products set stock_qty = stock_qty + new.quantity
       where id = new.product_id;
    end if;
    perform refresh_po_status(v_po);
  end if;
  return null;
end $$;

drop trigger if exists grn_item_sync on public.goods_receipt_items;
create trigger grn_item_sync
  after insert or update or delete on public.goods_receipt_items
  for each row execute function public.grn_item_sync();

-- ─────────────────────────────────────────────────────────────────────────────
-- 11. PURCHASE BILL LINES FROM A PO never move stock again (D-43)
-- ─────────────────────────────────────────────────────────────────────────────
-- 11a. Any line inserted into a bill that came from a PO is marked
create or replace function public.pbi_mark_po_lines()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from purchase_bills b
              where b.id = new.purchase_bill_id and b.purchase_order_id is not null) then
    new.stock_already_received := true;
  end if;
  return new;
end $$;

drop trigger if exists pbi_mark_po_lines on public.purchase_bill_items;
create trigger pbi_mark_po_lines
  before insert on public.purchase_bill_items
  for each row execute function public.pbi_mark_po_lines();

-- 11b. Stock trigger: same as before + skip marked lines
-- ↓↓ [kept from before] old body, replaced below – safe to delete later
-- begin
--   if tg_op in ('UPDATE', 'DELETE') and old.product_id is not null then
--     update products set stock_qty = stock_qty - old.quantity where id = old.product_id;
--   end if;
--   if tg_op in ('INSERT', 'UPDATE') and new.product_id is not null then
--     update products set stock_qty = stock_qty + new.quantity where id = new.product_id;
--   end if;
--   return null;
-- end
-- ↑↑ [kept from before] end
create or replace function public.purchase_item_stock_sync()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.product_id is not null
     and not coalesce(old.stock_already_received, false) then
    update products set stock_qty = stock_qty - old.quantity where id = old.product_id;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.product_id is not null
     and not coalesce(new.stock_already_received, false) then
    update products set stock_qty = stock_qty + new.quantity where id = new.product_id;
  end if;
  return null;
end $function$;

-- 11c. Billed quantity on the PO + non-deductible ITC totals on the bill
create or replace function public.pbi_po_links_sync()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_bill uuid; v_po uuid;
begin
  if tg_op in ('UPDATE','DELETE') and old.po_item_id is not null then
    update purchase_order_items
       set billed_qty = greatest(billed_qty - old.quantity, 0)
     where id = old.po_item_id
     returning po_id into v_po;
    perform refresh_po_status(v_po);
  end if;
  if tg_op in ('INSERT','UPDATE') and new.po_item_id is not null then
    update purchase_order_items
       set billed_qty = billed_qty + new.quantity
     where id = new.po_item_id
     returning po_id into v_po;
    perform refresh_po_status(v_po);
  end if;

  -- bill header: tax of non-deductible lines (D-46), used by GSTR-3B / ITC
  foreach v_bill in array array[
      case when tg_op <> 'INSERT' then old.purchase_bill_id end,
      case when tg_op <> 'DELETE' then new.purchase_bill_id end] loop
    if v_bill is not null then
      update purchase_bills b set
        itc_blocked_cgst = coalesce(s.c, 0),
        itc_blocked_sgst = coalesce(s.s, 0),
        itc_blocked_igst = coalesce(s.i, 0),
        itc_blocked_ugst = coalesce(s.u, 0)
      from (select sum(cgst_amount) c, sum(sgst_amount) s,
                   sum(igst_amount) i, sum(ugst_amount) u
              from purchase_bill_items
             where purchase_bill_id = v_bill and itc_eligible = false) s
      where b.id = v_bill;
    end if;
  end loop;
  return null;
end $$;

drop trigger if exists pbi_po_links_sync on public.purchase_bill_items;
create trigger pbi_po_links_sync
  after insert or update or delete on public.purchase_bill_items
  for each row execute function public.pbi_po_links_sync();

-- ─────────────────────────────────────────────────────────────────────────────
-- 12. update_purchase_bill: same as before + keeps PO link, ITC flag and GL
--     account of each line (the edit screen does not send them).
--     Lines are matched on product + name.
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function public.update_purchase_bill(p_bill_id uuid, p_header jsonb, p_items jsonb)
returns void language plpgsql as $function$
declare v_biz uuid; v_old jsonb;
begin
  select business_id into v_biz from purchase_bills where id = p_bill_id for update;
  if v_biz is null then raise exception 'Bill not found'; end if;

  update purchase_bills set
    vendor_id   = nullif(p_header->>'vendor_id', '')::uuid,
    bill_number = p_header->>'bill_number',
    bill_date   = (p_header->>'bill_date')::date,
    subtotal    = (p_header->>'subtotal')::bigint,
    cgst_total  = (p_header->>'cgst_total')::bigint,
    sgst_total  = (p_header->>'sgst_total')::bigint,
    igst_total  = (p_header->>'igst_total')::bigint,
    ugst_total  = (p_header->>'ugst_total')::bigint,
    total       = (p_header->>'total')::bigint,
    notes       = p_header->>'notes'
  where id = p_bill_id;

  -- NEW: remember the links of the old lines
  select coalesce(jsonb_agg(jsonb_build_object(
           'product_id', product_id, 'name', name,
           'po_item_id', po_item_id, 'po_cost_id', po_cost_id,
           'itc_eligible', itc_eligible, 'gl_account_id', gl_account_id)), '[]'::jsonb)
    into v_old
    from purchase_bill_items where purchase_bill_id = p_bill_id;

  delete from purchase_bill_items where purchase_bill_id = p_bill_id;   -- reverses the old stock

  insert into purchase_bill_items
    (purchase_bill_id, business_id, product_id, name, quantity, unit_price, tax_rate,
     cgst_amount, sgst_amount, igst_amount, ugst_amount, line_total,
     po_item_id, po_cost_id, itc_eligible, gl_account_id)
  select p_bill_id, v_biz, nullif(i->>'product_id', '')::uuid, i->>'name',
         (i->>'quantity')::numeric, (i->>'unit_price')::bigint, (i->>'tax_rate')::numeric,
         (i->>'cgst_amount')::bigint, (i->>'sgst_amount')::bigint,
         (i->>'igst_amount')::bigint, (i->>'ugst_amount')::bigint, (i->>'line_total')::bigint,
         coalesce(nullif(i->>'po_item_id', '')::uuid, m.po_item_id),
         coalesce(nullif(i->>'po_cost_id', '')::uuid, m.po_cost_id),
         coalesce((i->>'itc_eligible')::boolean, m.itc_eligible, true),
         coalesce(nullif(i->>'gl_account_id', '')::uuid, m.gl_account_id)
  from jsonb_array_elements(p_items) i
  left join lateral (
    select nullif(o->>'po_item_id', '')::uuid     as po_item_id,
           nullif(o->>'po_cost_id', '')::uuid     as po_cost_id,
           (o->>'itc_eligible')::boolean          as itc_eligible,
           nullif(o->>'gl_account_id', '')::uuid  as gl_account_id
      from jsonb_array_elements(v_old) o
     where (o->>'product_id') is not distinct from nullif(i->>'product_id', '')
       and (o->>'name') = (i->>'name')
     limit 1) m on true;                                                  -- adds the new stock
end $function$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 13. Realtime (the PO list streams)
-- ─────────────────────────────────────────────────────────────────────────────
do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and tablename = 'purchase_orders') then
    alter publication supabase_realtime add table public.purchase_orders;
  end if;
end $$;

commit;

-- ─────────────────────────────────────────────────────────────────────────────
-- CHECK (run after the migration; each should return rows / true)
-- select count(*) from information_schema.tables
--  where table_schema='public' and table_name in ('gl_accounts','purchase_orders',
--  'purchase_order_items','purchase_order_costs','goods_receipts','goods_receipt_items'); -- 6
-- select column_name from information_schema.columns
--  where table_name='purchase_bill_items' and column_name in
--  ('po_item_id','po_cost_id','itc_eligible','gl_account_id','stock_already_received'); -- 5 rows
-- ─────────────────────────────────────────────────────────────────────────────
