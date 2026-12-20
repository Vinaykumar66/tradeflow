-- ============================================================================
-- 20261220_dashboard_layouts.sql – editable dashboard: each user's own tile
-- layout per business (follows the user to every device).
-- layout = JSON list of tiles in order: [{"id":"rev_today","span":1}, …]
-- Additive only (R-27). Run on DEV. Safe to run twice.
-- ============================================================================
begin;

create table if not exists public.user_dashboard_layouts (
  uid          uuid not null default auth.uid(),
  business_id  uuid not null references public.businesses(id) on delete cascade,
  layout       jsonb not null default '[]'::jsonb,
  updated_at   timestamptz not null default now(),
  primary key (uid, business_id)
);

alter table public.user_dashboard_layouts enable row level security;

-- a user reads and writes only their own layout, in a business they belong to
drop policy if exists user_dashboard_layouts_own on public.user_dashboard_layouts;
create policy user_dashboard_layouts_own on public.user_dashboard_layouts
  for all
  using (uid = auth.uid()
         and business_id in (select bm.business_id from public.business_members bm
                             where bm.uid = auth.uid() and bm.is_active = true))
  with check (uid = auth.uid()
         and business_id in (select bm.business_id from public.business_members bm
                             where bm.uid = auth.uid() and bm.is_active = true));

commit;

-- CHECK: select count(*) from public.user_dashboard_layouts;  -- 0, no error
