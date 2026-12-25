-- =====================================================================
-- TradeFlow - Change log: on/off switch and one-year clean-up (2026-12-25)
-- Run after 20261224_change_log.sql. Run on dev first.
--
--  * The log is OFF for every business until the owner or an admin turns it on.
--  * Entries older than one year are deleted for good, every night.
--  * Do not run the whole 20261224 file again after this one: it would bring
--    back the old trigger function without the switch. If that happens,
--    run this file again.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. The switch: one row per business. No row = off.
-- ---------------------------------------------------------------------
create table if not exists public.change_log_settings (
  business_id uuid primary key references public.businesses(id) on delete cascade,
  is_on       boolean     not null default false,
  changed_at  timestamptz not null default now(),
  changed_by  uuid
);

alter table public.change_log_settings enable row level security;

drop policy if exists change_log_settings_read on public.change_log_settings;
create policy change_log_settings_read on public.change_log_settings
  for select to authenticated
  using (business_id in (select public.change_log_businesses()));

-- The app can read the switch, but only set_change_log() below can change it
revoke all on public.change_log_settings from public, anon, authenticated;
grant select on public.change_log_settings to authenticated;

-- Used by the trigger
create or replace function public.change_log_is_on(p_business_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select coalesce((select s.is_on from public.change_log_settings s
                   where s.business_id = p_business_id), false);
$$;
revoke all on function public.change_log_is_on(uuid) from public, anon, authenticated;

-- Used by the switch in the Admin screen. Owner and admin only.
-- Turning the log on or off is always written to the log itself.
create or replace function public.set_change_log(p_business_id uuid, p_is_on boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_was_on boolean := public.change_log_is_on(p_business_id);
  v_name text;
  v_role text;
begin
  if p_is_on is null or not public.can_read_change_logs(p_business_id) then
    raise exception 'Only the owner and admins can turn the change log on or off';
  end if;
  if v_was_on = p_is_on then
    return;
  end if;

  insert into public.change_log_settings (business_id, is_on, changed_at, changed_by)
  values (p_business_id, p_is_on, now(), auth.uid())
  on conflict (business_id) do update
    set is_on = excluded.is_on, changed_at = excluded.changed_at, changed_by = excluded.changed_by;

  select coalesce(nullif(btrim(m.name), ''), nullif(btrim(m.email), '')), m.role_value::text
    into v_name, v_role
  from public.business_members m
  where m.uid = auth.uid() and m.business_id = p_business_id
  limit 1;

  insert into public.change_logs
    (business_id, section, area, table_name, record_id, record_label, action, changes,
     actor_uid, actor_name, actor_role)
  values
    (p_business_id, 'admin', 'business', 'change_log_settings', p_business_id::text, 'Change log', 'changed',
     jsonb_build_object('change_log', jsonb_build_object(
       'old', case when v_was_on then 'On' else 'Off' end,
       'new', case when p_is_on  then 'On' else 'Off' end)),
     auth.uid(), coalesce(v_name, auth.jwt() ->> 'email', auth.uid()::text), coalesce(v_role, ''));
end;
$$;
revoke all on function public.set_change_log(uuid, boolean) from public, anon;
grant execute on function public.set_change_log(uuid, boolean) to authenticated;


-- ---------------------------------------------------------------------
-- 2. The trigger function, now with the switch.
--    The triggers on the tables stay as they are.
-- ---------------------------------------------------------------------
create or replace function public.write_change_log()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_section     text := tg_argv[0];
  v_area        text := tg_argv[1];
  v_is_line     boolean := tg_argv[2] = 'true';
  v_parent_tab  text := nullif(tg_argv[3], '');
  v_parent_col  text := nullif(tg_argv[4], '');

  v_old         jsonb;     -- row before
  v_new         jsonb;     -- row after
  v_row         jsonb;     -- the row we describe (new, or old when removed)
  v_flat_old    jsonb;
  v_flat_new    jsonb;

  v_business    uuid;
  v_parent_id   text;
  v_parent      jsonb;
  v_parent_name text := '';
  v_record_id   text;
  v_label       text;
  v_doc_type    text;

  v_action      text;
  v_changes     jsonb := '{}'::jsonb;
  v_field       text;
  v_before      jsonb;
  v_after       jsonb;

  v_uid         uuid := auth.uid();
  v_actor       text;
  v_role        text;

  -- Technical columns nobody needs in a log
  c_skip constant text[] := array['id','business_id','created_at','updated_at','last_updated_at',
                                  'last_updated_by','created_by','updated_by','deleted_by',
                                  'template_snapshot','search_text','uid'];
begin
  if tg_op <> 'INSERT' then v_old := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then v_new := to_jsonb(new); end if;
  v_row := coalesce(v_new, v_old);

  -- ---- switch: stop early when the log is off for this business ----
  if tg_table_name = 'businesses' then
    v_business := (v_row ->> 'id')::uuid;
  else
    v_business := (v_row ->> 'business_id')::uuid;
  end if;
  if v_business is not null and not public.change_log_is_on(v_business) then
    return null;
  end if;

  -- ---- parent document and business ----
  if v_parent_tab is not null and v_parent_col is not null then
    v_parent_id := v_row ->> v_parent_col;
    if v_parent_id is not null then
      execute format('select to_jsonb(p) from public.%I p where p.id = $1::uuid', v_parent_tab)
        into v_parent using v_parent_id;
      v_parent_name := coalesce(public.change_log_label(v_parent), '');
    end if;
  end if;

  if tg_table_name = 'businesses' then
    v_business := (v_row ->> 'id')::uuid;
  else
    v_business := coalesce((v_row ->> 'business_id')::uuid, (v_parent ->> 'business_id')::uuid);
  end if;

  -- parent already removed in the same step: take its details from its own log entry
  if v_parent is null and v_parent_id is not null then
    select l.business_id, l.record_label, l.changes #>> '{document_type,old}'
      into v_business, v_parent_name, v_doc_type
    from public.change_logs l
    where l.table_name = v_parent_tab and l.record_id = v_parent_id
    order by l.id desc limit 1;
    v_business    := coalesce(v_business, (v_row ->> 'business_id')::uuid);
    v_parent_name := coalesce(v_parent_name, '');
  end if;

  -- a shared row that belongs to no business (e.g. a common tax code)
  if v_business is null then
    return null;
  end if;

  -- lines get their business from the parent, so check the switch again
  if not public.change_log_is_on(v_business) then
    return null;
  end if;

  -- ---- what changed ----
  v_flat_old := public.change_log_flatten(coalesce(v_old, '{}'::jsonb));
  v_flat_new := public.change_log_flatten(coalesce(v_new, '{}'::jsonb));

  for v_field in
    select k from jsonb_object_keys(v_flat_old || v_flat_new) as t(k) order by k
  loop
    continue when v_field = any (c_skip);
    continue when tg_table_name = 'business_invites' and v_field in ('code', 'invite_code');

    v_before := nullif(v_flat_old -> v_field, 'null'::jsonb);
    v_after  := nullif(v_flat_new -> v_field, 'null'::jsonb);
    continue when v_before is not distinct from v_after;

    if tg_op <> 'UPDATE' then
      -- new / removed rows: leave out empty values and links to other rows
      continue when coalesce(v_before, v_after) in ('""'::jsonb, '[]'::jsonb, '{}'::jsonb);
      continue when v_field = v_parent_col;
    else
      -- a counter that moved on by one is normal numbering, not a user change
      if v_field like 'next%number' and jsonb_typeof(v_before) = 'number'
         and jsonb_typeof(v_after) = 'number'
         and (v_after #>> '{}')::numeric = (v_before #>> '{}')::numeric + 1 then
        continue;
      end if;
    end if;

    v_changes := v_changes || jsonb_build_object(v_field, jsonb_strip_nulls(jsonb_build_object(
      'old', public.change_log_value(v_field, v_before),
      'new', public.change_log_value(v_field, v_after))));
  end loop;

  -- saved without changing anything: no log entry
  if tg_op = 'UPDATE' and v_changes = '{}'::jsonb then
    return null;
  end if;

  -- ---- which action ----
  if tg_op = 'INSERT' then
    v_action := 'created';
  elsif tg_op = 'DELETE' then
    v_action := 'removed';                      -- gone for good (drafts, reversed receipts, lines)
  elsif (v_old ->> 'deleted_at') is null and (v_new ->> 'deleted_at') is not null then
    v_action := 'deleted';                      -- moved to Deleted (R-43)
  elsif (v_old ->> 'deleted_at') is not null and (v_new ->> 'deleted_at') is null then
    v_action := 'restored';
  elsif (v_new ->> 'status') = 'cancelled' and (v_old ->> 'status') is distinct from 'cancelled' then
    v_action := 'cancelled';
  else
    v_action := 'changed';
  end if;

  -- ---- tab: the invoices table holds several document types ----
  if v_area = '@document_type' then
    v_doc_type := coalesce(v_doc_type, v_parent ->> 'document_type', v_row ->> 'document_type');
    v_area := case v_doc_type
      when 'credit_note' then 'credit_notes'
      when 'quotation'   then 'quotations'
      when 'proforma'    then 'proformas'
      when 'estimate'    then 'estimates'
      when 'sales_order' then 'sales_orders'
      when 'kot'         then 'kot'
      else 'invoices'
    end;
  end if;

  -- ---- readable names ----
  v_record_id := coalesce(v_row ->> 'id', v_row ->> 'uid', v_row ->> 'doc_type',
                          concat_ws(' ', v_row ->> 'document_type', v_row ->> 'entity_type', v_row ->> 'period_key'));
  v_label := public.change_log_label(
    case when tg_table_name = 'business_invites' then v_row - 'code' - 'invite_code' else v_row end);
  if v_label = '' then
    -- a line without its own name: use its product
    foreach v_field in array array['product_id','component_id','component_product_id','item_product_id','item_id'] loop
      if v_label = '' and v_field is distinct from v_parent_col and (v_row ->> v_field) is not null then
        v_label := public.change_log_value(v_field, v_row -> v_field) #>> '{}';
      end if;
    end loop;
  end if;

  -- ---- who ----
  if v_uid is not null then
    select coalesce(nullif(btrim(m.name), ''), nullif(btrim(m.email), '')), m.role_value::text
      into v_actor, v_role
    from public.business_members m
    where m.uid = v_uid and m.business_id = v_business
    limit 1;
    v_actor := coalesce(v_actor, nullif(auth.jwt() ->> 'email', ''), v_uid::text);
  end if;

  insert into public.change_logs
    (business_id, section, area, table_name, record_id, record_label, parent_id, parent_label,
     is_line, action, is_automatic, changes, actor_uid, actor_name, actor_role)
  values
    (v_business, v_section, v_area, tg_table_name, v_record_id, coalesce(v_label, ''),
     v_parent_id, v_parent_name, v_is_line, v_action, pg_trigger_depth() > 1, v_changes,
     v_uid, coalesce(v_actor, 'System'), coalesce(v_role, ''));

  return null;

exception when others then
  -- A logging problem must never stop an invoice from being saved.
  -- It shows up in Supabase -> Logs -> Postgres.
  raise warning 'change log failed on %: % (%)', tg_table_name, sqlerrm, sqlstate;
  return null;
end;
$$;
revoke all on function public.write_change_log() from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- 3. Keep one year
-- ---------------------------------------------------------------------
-- Small index so the nightly clean-up finds old entries quickly
create index if not exists change_logs_changed_at_idx
  on public.change_logs using brin (changed_at);

create or replace function public.clear_old_change_logs()
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  v_count bigint;
begin
  delete from public.change_logs where changed_at < now() - interval '1 year';
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;
revoke all on function public.clear_old_change_logs() from public, anon, authenticated;

notify pgrst, 'reload schema';

-- Every night at 20:30 UTC = 02:00 in India.
-- If this gives an error: Supabase dashboard -> Integrations -> Cron -> enable,
-- then run this file again.
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('clear-old-change-logs', '30 20 * * *',
                     'select public.clear_old_change_logs()');


-- ---------------------------------------------------------------------
-- 4. CHECK: must show 1 row, active = true
-- ---------------------------------------------------------------------
select jobname, schedule, command, active
from cron.job
where jobname = 'clear-old-change-logs';
