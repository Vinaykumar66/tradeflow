-- ============================================================================
-- 20261220_po_texts.sql – PO header text + item text, each with a
-- "print on the PO" switch. Additive only (R-27). Run on DEV.
-- Run after 20261219_purchase_orders.sql. Safe to run twice.
-- ============================================================================
begin;

-- Header text = text for the vendor (printed when print_header_text = true).
-- purchase_orders.notes stays as INTERNAL notes (never printed from now on).
alter table public.purchase_orders
  add column if not exists header_text text,
  add column if not exists print_header_text boolean not null default true;

-- Item text = purchase_order_items.description (already exists, now multi-line);
-- printed under the item when print_item_text = true.
alter table public.purchase_order_items
  add column if not exists print_item_text boolean not null default true;

commit;

-- CHECK: should return 3 rows
-- select table_name, column_name from information_schema.columns
--  where (table_name = 'purchase_orders' and column_name in ('header_text','print_header_text'))
--     or (table_name = 'purchase_order_items' and column_name = 'print_item_text');
