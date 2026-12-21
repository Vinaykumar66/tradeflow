-- ============================================================================
-- 20261221_decimal_stock_and_numbering.sql
--  1. DECIMAL STOCK (G-34): products.stock_qty integer → numeric(14,3).
--     0.5 kg / 0.75 m are kept exactly (before: rounded to whole units).
--  2. DOCUMENT NUMBER RANGES (R-40, D-56): one row per business + document
--     type – prefix, format, reset period. Numbers come from
--     next_document_number(); the period key is worked out in Dart (R-19).
--     Tax invoices move from businesses.next_invoice_number to this system
--     and CONTINUE from the current number.
--  3. purchase_bills.doc_number – our own number for every purchase bill
--     (the vendor's bill number stays in bill_number).
-- Run on DEV. Safe to run twice. Add to the first prod setup list.
-- ============================================================================
begin;

-- ── 1. decimal stock ─────────────────────────────────────────────────────
-- If this fails with "cannot alter type of a column used by a view or rule",
-- send me the view name from the error.
alter table public.products
  alter column stock_qty type numeric(14,3) using stock_qty::numeric(14,3);
alter table public.products alter column stock_qty set default 0;

-- ── 2. document number ranges ────────────────────────────────────────────
create table if not exists public.document_number_ranges (
  business_id uuid not null references public.businesses(id) on delete cascade,
  doc_type    text not null,     -- invoice, credit_note, quotation, proforma,
                                 -- estimate, sales_order, purchase_order,
                                 -- goods_receipt, purchase_bill
  prefix      text not null default '',
  format      text not null default '{PREFIX}/{FY}/{SEQ:4}',
  reset       text not null default 'fiscal_year',
  updated_at  timestamptz not null default now(),
  primary key (business_id, doc_type),
  constraint dnr_reset_chk
    check (reset in ('fiscal_year','calendar_year','monthly','never')),
  constraint dnr_format_seq_chk check (format like '%{SEQ%')
);

alter table public.document_number_ranges enable row level security;
-- members read; only owner / admin change (number ranges are admin settings)
drop policy if exists dnr_member_read on public.document_number_ranges;
create policy dnr_member_read on public.document_number_ranges for select
  using (business_id in (select bm.business_id from public.business_members bm
                         where bm.uid = auth.uid() and bm.is_active = true));
drop policy if exists dnr_admin_write on public.document_number_ranges;
create policy dnr_admin_write on public.document_number_ranges for all
  using (business_id in (select bm.business_id from public.business_members bm
                         where bm.uid = auth.uid() and bm.is_active = true
                           and bm.role_value in ('owner','admin')))
  with check (business_id in (select bm.business_id from public.business_members bm
                         where bm.uid = auth.uid() and bm.is_active = true
                           and bm.role_value in ('owner','admin')));

-- Existing businesses keep numbering exactly as today:
-- tax invoices: same prefix + format, never reset, continue the counter
insert into public.document_number_ranges (business_id, doc_type, prefix, format, reset)
select b.id, 'invoice', coalesce(b.invoice_prefix, 'INV'),
       coalesce(nullif(b.invoice_number_format, ''), '{PREFIX}/{YEAR}/{SEQ:4}'), 'never'
  from public.businesses b
on conflict (business_id, doc_type) do nothing;

insert into public.document_number_counters
       (business_id, document_type, period_key, prefix, next_number)
select b.id, 'invoice', 'ALL', coalesce(b.invoice_prefix, 'INV'),
       greatest(coalesce(b.next_invoice_number, 1), 1)
  from public.businesses b
on conflict (business_id, document_type, period_key)
do update set next_number = greatest(document_number_counters.next_number,
                                     excluded.next_number);

-- quotation / proforma / estimate / credit note / sales order:
-- same "{PREFIX}/{YEAR}/{SEQ:4}" as before, never reset, continue counters
insert into public.document_number_ranges (business_id, doc_type, prefix, format, reset)
select b.id, t.doc_type, t.prefix, '{PREFIX}/{YEAR}/{SEQ:4}', 'never'
  from public.businesses b
 cross join (values ('quotation','QUO'), ('proforma','PRO'), ('estimate','EST'),
                    ('credit_note','CN'), ('sales_order','SO')) t(doc_type, prefix)
on conflict (business_id, doc_type) do nothing;

-- one 'ALL' counter per old type, at the highest number used so far
insert into public.document_number_counters
       (business_id, document_type, period_key, prefix, next_number)
select business_id, document_type, 'ALL', max(prefix), max(next_number)
  from public.document_number_counters
 where document_type in ('quotation','proforma','estimate','credit_note','sales_order')
 group by business_id, document_type
on conflict (business_id, document_type, period_key)
do update set next_number = greatest(document_number_counters.next_number,
                                     excluded.next_number);
-- (PO, goods receipt and purchase bill use the defaults: fiscal year reset)

-- PO and goods receipt numbers continue: their old counters used the
-- April fiscal year key ('26-27'). Copy the highest number into the key the
-- app now uses for this fiscal year ('FY:2026-27', or 'FY:2026' when the
-- business's fiscal year starts in January).
insert into public.document_number_counters
       (business_id, document_type, period_key, prefix, next_number)
select c.business_id, c.document_type,
       'FY:' || fy.y || case when fy.m = 1 then ''
                             else '-' || lpad(((fy.y + 1) % 100)::text, 2, '0') end,
       max(c.prefix), max(c.next_number)
  from public.document_number_counters c
  join public.businesses b on b.id = c.business_id
  cross join lateral (
    select coalesce(nullif(b.fiscal_year_start_month, 0), 1) as m,
           case when extract(month from current_date)::int
                     >= coalesce(nullif(b.fiscal_year_start_month, 0), 1)
                then extract(year from current_date)::int
                else extract(year from current_date)::int - 1 end as y
  ) fy
 where c.document_type in ('purchase_order', 'goods_receipt')
   and c.period_key not like '%:%' and c.period_key <> 'ALL'
 group by c.business_id, c.document_type, fy.y, fy.m
on conflict (business_id, document_type, period_key)
do update set next_number = greatest(document_number_counters.next_number,
                                     excluded.next_number);

-- ── 3. our own purchase bill number ─────────────────────────────────────
alter table public.purchase_bills add column if not exists doc_number text;
create unique index if not exists purchase_bills_business_doc_number_uidx
  on public.purchase_bills (business_id, doc_number) where doc_number is not null;

commit;

-- CHECK 1: select data_type from information_schema.columns
--          where table_name='products' and column_name='stock_qty';   -- numeric
-- CHECK 2: select doc_type, prefix, format, reset from document_number_ranges;
-- CHECK 3: select document_type, period_key, next_number from document_number_counters
--          where document_type = 'invoice';   -- = your next invoice number
