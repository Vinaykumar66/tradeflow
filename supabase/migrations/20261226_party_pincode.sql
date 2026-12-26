-- 20261226_party_pincode.sql
-- PIN code on customers and vendors (address fields). Additive only.
-- Run on DEV (statement by statement). Add to the first prod setup (§11).
-- No new table, so no change-log trigger is needed (R-44): the existing
-- triggers on customers / vendors record the new column automatically.

alter table public.customers add column if not exists pincode text;

alter table public.vendors add column if not exists pincode text;

notify pgrst, 'reload schema';

-- CHECK (must show 2 rows)
select table_name, column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name in ('customers', 'vendors')
  and column_name = 'pincode'
order by 1;
