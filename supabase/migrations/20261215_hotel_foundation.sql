-- =====================================================================
-- TradeFlow – Hotel / restaurant foundation (2026-12-15)
-- Run on DEV in Supabase SQL Editor (paste the whole file → Run).
-- Safe to run twice: every statement uses IF NOT EXISTS / DROP IF EXISTS.
-- Adds: roles list, waiter codes, team-member access fix, tables,
--       KOT / tip / waiter fields, GST option + ITC flag, food type,
--       bundles (BOM), menu import table.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Helper functions used by the security rules below.
--    SECURITY DEFINER = they read business_members without being
--    blocked by its own security rules (no loops).
-- ---------------------------------------------------------------------
create or replace function public.is_active_member(p_business_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from business_members m
    where m.business_id = p_business_id
      and m.uid = auth.uid()
      and coalesce(m.is_active, true) = true);
$$;

-- Owner and admin have full access (D-28)
create or replace function public.is_business_admin(p_business_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from business_members m
    where m.business_id = p_business_id
      and m.uid = auth.uid()
      and coalesce(m.is_active, true) = true
      and m.role_value in ('owner', 'admin'));
$$;

-- ---------------------------------------------------------------------
-- 1. Team members: everyone in the business can SEE the team (needed for
--    the waiter dropdown); only owner/admin can CHANGE a member
--    (deactivate, role, waiter code).
--    Today's rules only let a user see their OWN row, so the Team members
--    screen shows only yourself and "deactivate" silently does nothing.
-- ---------------------------------------------------------------------
drop policy if exists business_members_team_read on public.business_members;
create policy business_members_team_read on public.business_members
  for select using (public.is_active_member(business_id));

drop policy if exists business_members_admin_update on public.business_members;
create policy business_members_admin_update on public.business_members
  for update using (public.is_business_admin(business_id))
  with check (public.is_business_admin(business_id));

-- Waiter / staff code, e.g. W01. Set by owner or admin. Unique per business.
alter table public.business_members
  add column if not exists staff_code varchar(10);
alter table public.business_members drop constraint if exists business_members_staff_code_chk;
alter table public.business_members add constraint business_members_staff_code_chk
  check (staff_code is null or staff_code ~ '^[A-Z0-9]{1,10}$');
create unique index if not exists business_members_staff_code_uidx
  on public.business_members (business_id, staff_code) where staff_code is not null;

-- ---------------------------------------------------------------------
-- 2. Roles list per business (owner/admin create new roles, e.g. waiter,
--    steward, cashier). Screen permissions stay in role_permissions,
--    keyed by the same role_value.
-- ---------------------------------------------------------------------
create table if not exists public.business_roles (
  business_id uuid not null references public.businesses(id) on delete cascade,
  role_value  text not null,              -- e.g. 'waiter' (saved on business_members.role_value)
  label       text not null,              -- e.g. 'Waiter / Steward' (shown to users)
  is_system   boolean not null default false, -- owner/admin: cannot be edited or deleted
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  primary key (business_id, role_value),
  constraint business_roles_value_chk check (role_value ~ '^[a-z][a-z0-9_]{1,29}$')
);
alter table public.business_roles enable row level security;

drop policy if exists business_roles_read on public.business_roles;
create policy business_roles_read on public.business_roles
  for select using (public.is_active_member(business_id));

drop policy if exists business_roles_insert on public.business_roles;
create policy business_roles_insert on public.business_roles
  for insert with check (public.is_business_admin(business_id) and not is_system);

drop policy if exists business_roles_update on public.business_roles;
create policy business_roles_update on public.business_roles
  for update using (public.is_business_admin(business_id) and not is_system)
  with check (public.is_business_admin(business_id) and not is_system);

drop policy if exists business_roles_delete on public.business_roles;
create policy business_roles_delete on public.business_roles
  for delete using (public.is_business_admin(business_id) and not is_system);

-- Default roles for every business (new ones get them from the trigger below)
create or replace function public.seed_business_roles()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into business_roles (business_id, role_value, label, is_system, sort_order) values
    (new.id, 'owner',       'Owner',       true,  1),
    (new.id, 'admin',       'Admin',       true,  2),
    (new.id, 'salesperson', 'Salesperson', false, 3),
    (new.id, 'accountant',  'Accountant',  false, 4)
  on conflict do nothing;
  -- Hotels / restaurants also get a waiter role
  if new.business_type = 'restaurant' then
    insert into business_roles (business_id, role_value, label, is_system, sort_order)
    values (new.id, 'waiter', 'Waiter / Steward', false, 5)
    on conflict do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists businesses_seed_roles on public.businesses;
create trigger businesses_seed_roles
  after insert or update of business_type on public.businesses
  for each row execute function public.seed_business_roles();

-- Seed existing businesses once
insert into public.business_roles (business_id, role_value, label, is_system, sort_order)
select b.id, r.role_value, r.label, r.is_system, r.sort_order
from public.businesses b
cross join (values ('owner','Owner',true,1), ('admin','Admin',true,2),
                   ('salesperson','Salesperson',false,3), ('accountant','Accountant',false,4))
           as r(role_value, label, is_system, sort_order)
on conflict do nothing;

insert into public.business_roles (business_id, role_value, label, is_system, sort_order)
select b.id, 'waiter', 'Waiter / Steward', false, 5
from public.businesses b where b.business_type = 'restaurant'
on conflict do nothing;

-- ---------------------------------------------------------------------
-- 3. Business settings for hotels (owner/admin change them in Settings)
-- ---------------------------------------------------------------------
alter table public.businesses
  -- When the KOT number starts again from 1
  add column if not exists kot_numbering_reset text not null default 'daily',
  -- 'login'   = KOT takes the logged-in member's waiter code automatically
  -- 'dropdown'= waiter is picked from a list (shared billing device)
  add column if not exists waiter_pick_mode text not null default 'login',
  -- Restaurant GST choice: 5% without ITC, 18% with ITC, or not decided yet
  add column if not exists restaurant_gst_option text not null default 'not_set',
  -- false = input tax credit not allowed (5% restaurants): GSTR-3B skips ITC
  add column if not exists itc_eligible boolean not null default true,
  -- Optional tip on the bill (non-taxable)
  add column if not exists tips_enabled boolean not null default false;

alter table public.businesses drop constraint if exists businesses_kot_reset_chk;
alter table public.businesses add constraint businesses_kot_reset_chk
  check (kot_numbering_reset in ('daily','monthly','fiscal_year','calendar_year','never'));
alter table public.businesses drop constraint if exists businesses_waiter_pick_chk;
alter table public.businesses add constraint businesses_waiter_pick_chk
  check (waiter_pick_mode in ('login','dropdown'));
alter table public.businesses drop constraint if exists businesses_restaurant_gst_chk;
alter table public.businesses add constraint businesses_restaurant_gst_chk
  check (restaurant_gst_option in ('5_no_itc','18_with_itc','not_set'));

-- ---------------------------------------------------------------------
-- 4. Restaurant tables (fixed list kept by owner/admin)
-- ---------------------------------------------------------------------
create table if not exists public.restaurant_tables (
  id          uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  table_no    varchar(10) not null,       -- e.g. T1, 12, AC-3
  area        text,                       -- e.g. AC hall, Garden (optional)
  seats       integer,
  sort_order  integer not null default 0,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  constraint restaurant_tables_no_uniq unique (business_id, table_no)
);
alter table public.restaurant_tables enable row level security;

drop policy if exists restaurant_tables_read on public.restaurant_tables;
create policy restaurant_tables_read on public.restaurant_tables
  for select using (public.is_active_member(business_id));
drop policy if exists restaurant_tables_write on public.restaurant_tables;
create policy restaurant_tables_write on public.restaurant_tables
  for all using (public.is_business_admin(business_id))
  with check (public.is_business_admin(business_id));

-- ---------------------------------------------------------------------
-- 5. KOT, table, waiter and tip on invoices
--    A KOT is an invoices row with document_type = 'kot' and
--    status 'open' → 'converted' (or 'cancelled').
--    Converting: one or more KOTs → ONE tax invoice; each KOT keeps
--    converted_to_invoice_id (R-10). KOTs never carry a customer_id,
--    so they never touch customer outstanding.
-- ---------------------------------------------------------------------
alter table public.invoices
  add column if not exists table_id    uuid references public.restaurant_tables(id) on delete set null,
  add column if not exists table_no    text,     -- snapshot (R-08)
  add column if not exists waiter_uid  uuid,
  add column if not exists waiter_code text,     -- snapshot, e.g. W01
  add column if not exists waiter_name text,     -- snapshot
  add column if not exists kot_refs    text,     -- on the tax invoice: "KOT-12, KOT-15"
  add column if not exists tip_amount  integer not null default 0; -- paise, non-taxable

alter table public.invoices drop constraint if exists invoices_tip_chk;
alter table public.invoices add constraint invoices_tip_chk check (tip_amount >= 0);

-- Fast "open KOTs per table" list
create index if not exists invoices_open_kot_idx
  on public.invoices (business_id, table_id)
  where document_type = 'kot' and status = 'open';

-- ---------------------------------------------------------------------
-- 6. Products: food type + bundles (BOM)
--    A bundle (combo, TV + installation) lists component items.
--    On the invoice the bundle is expanded into its component lines,
--    each with its own price and GST rate, and the bundle discount is
--    applied to each line. Components keep their own stock.
-- ---------------------------------------------------------------------
alter table public.products
  add column if not exists food_type text,
  add column if not exists is_bundle boolean not null default false,
  add column if not exists bundle_discount_pct numeric(5,2) not null default 0;

alter table public.products drop constraint if exists products_food_type_chk;
alter table public.products add constraint products_food_type_chk
  check (food_type is null or food_type in ('veg','non_veg','egg'));
alter table public.products drop constraint if exists products_bundle_disc_chk;
alter table public.products add constraint products_bundle_disc_chk
  check (bundle_discount_pct >= 0 and bundle_discount_pct <= 100);
-- The bundle itself never holds stock; its components do
alter table public.products drop constraint if exists products_bundle_no_stock_chk;
alter table public.products add constraint products_bundle_no_stock_chk
  check (not is_bundle or coalesce(track_inventory, true) = false);

create table if not exists public.product_components (
  id                   uuid primary key default gen_random_uuid(),
  business_id          uuid not null references public.businesses(id) on delete cascade,
  bundle_product_id    uuid not null references public.products(id) on delete cascade,
  component_product_id uuid not null references public.products(id),
  qty                  numeric(12,3) not null default 1,
  is_free              boolean not null default false, -- e.g. free installation (100% discount)
  sort_order           integer not null default 0,
  created_at           timestamptz not null default now(),
  constraint product_components_qty_chk check (qty > 0),
  constraint product_components_not_self_chk check (bundle_product_id <> component_product_id),
  constraint product_components_uniq unique (bundle_product_id, component_product_id)
);
alter table public.product_components enable row level security;

drop policy if exists product_components_access on public.product_components;
create policy product_components_access on public.product_components
  for all using (public.is_active_member(business_id))
  with check (public.is_active_member(business_id));

-- Invoice lines remember which bundle they came from (for printing as a group)
alter table public.invoice_items
  add column if not exists bundle_product_id uuid,
  add column if not exists bundle_name text;

-- ---------------------------------------------------------------------
-- 7. Menu import (≈200 items). Fill the CSV template, import it into
--    menu_import (Table Editor → Import CSV), then run:
--        select public.import_menu('<your business id>');
--    Only the SQL Editor can run import_menu (not the app).
-- ---------------------------------------------------------------------
create table if not exists public.menu_import (
  id            bigint generated always as identity primary key,
  name          text not null,
  category      text,
  price         numeric(12,2) not null,    -- in rupees, e.g. 185.00
  short_code    text,
  food_type     text,                      -- veg / non_veg / egg
  unit          text,                      -- plate, glass, piece… (default plate)
  hsn_sac       text,                      -- default 996331 (restaurant service)
  tax_rate      numeric(5,2),              -- default 5
  tax_inclusive boolean,                   -- default true (menu price includes GST)
  business_id   uuid,                      -- filled by import_menu
  imported_at   timestamptz                -- filled by import_menu
);
alter table public.menu_import enable row level security; -- no policies = app cannot read/write it

create or replace function public.import_menu(p_business_id uuid)
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v_count integer;
begin
  insert into products (
    business_id, name, category, selling_price, mrp, short_code, food_type,
    unit, hsn_sac_code, tax_rate, tax_inclusive, item_type, track_inventory,
    sku, description, is_active)
  select
    p_business_id,
    trim(m.name),
    nullif(trim(m.category), ''),
    round(m.price * 100)::int,            -- rupees → paise (R-01)
    round(m.price * 100)::int,
    nullif(upper(trim(m.short_code)), ''),
    nullif(replace(replace(lower(trim(m.food_type)), '-', '_'), ' ', '_'), ''),
    coalesce(nullif(trim(m.unit), ''), 'plate'),
    coalesce(nullif(trim(m.hsn_sac), ''), '996331'),
    coalesce(m.tax_rate, 5),
    coalesce(m.tax_inclusive, true),
    'service',                            -- dishes are a service (SAC 996331)
    false,                                -- no stock tracking
    '',                                   -- sku (model needs a string)
    '',                                   -- description (model needs a string)
    true
  from menu_import m
  where m.imported_at is null;

  get diagnostics v_count = row_count;

  update menu_import
     set imported_at = now(), business_id = p_business_id
   where imported_at is null;

  return v_count;                          -- number of items added
end;
$$;
revoke all on function public.import_menu(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 8. Realtime for the new tables (live screens: Roles, Permission
--    Settings, Tables). Added 17.12.2026 – already run on dev.
-- ---------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array['business_roles', 'restaurant_tables'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
