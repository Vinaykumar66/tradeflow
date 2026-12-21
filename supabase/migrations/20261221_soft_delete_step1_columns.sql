-- 20261221_soft_delete_step1_columns.sql
-- R-43 soft delete – STEP 1 of 2: columns only (additive, safe).
-- Run on DEV, statement by statement. Add to the first prod setup (§11).
-- Nothing changes in behaviour yet: triggers, delete/restore functions and
-- the hard-delete block come in STEP 2.

-- 1. Purchase bills
alter table public.purchase_bills add column if not exists deleted_at timestamptz;
alter table public.purchase_bills add column if not exists deleted_by uuid;

-- 2. Invoices (all document types: invoice, quotation, SO, KOT …)
alter table public.invoices add column if not exists deleted_at timestamptz;
alter table public.invoices add column if not exists deleted_by uuid;

-- 3. Fast "active only" lists
create index if not exists purchase_bills_active_idx
  on public.purchase_bills (business_id, bill_date) where deleted_at is null;
create index if not exists invoices_active_idx
  on public.invoices (business_id) where deleted_at is null;

-- CHECK (must show 4 rows)
select table_name, column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name in ('invoices', 'purchase_bills')
  and column_name in ('deleted_at', 'deleted_by')
order by 1, 2;
