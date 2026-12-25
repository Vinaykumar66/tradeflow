-- =====================================================================
-- TradeFlow - Change log (2026-12-24)
-- Records every create / change / delete per business, using triggers.
--
--  * Additive only: 1 new table, new functions, 1 new trigger per table.
--  * Existing tables, triggers and audit_logs are not touched.
--  * Safe to run again (for example after adding a new table).
--  * Run on dev first. Works statement by statement in the SQL editor.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. The log table
-- ---------------------------------------------------------------------
create table if not exists public.change_logs (
  id            bigint generated always as identity primary key,
  business_id   uuid        not null,   -- no foreign key on purpose: the log outlives the record
  changed_at    timestamptz not null default clock_timestamp(),
  section       text        not null,   -- sales / purchases / masters / admin
  area          text        not null,   -- the tab inside the section, e.g. customers
  table_name    text        not null,
  record_id     text,
  record_label  text        not null default '',   -- e.g. "CUST00042 - Ravi Stores"
  parent_id     text,                              -- e.g. the invoice of an invoice line
  parent_label  text        not null default '',   -- e.g. "INV/26-27/0012"
  is_line       boolean     not null default false, -- true = item line of a document
  action        text        not null,   -- created / changed / cancelled / deleted / restored / removed
  is_automatic  boolean     not null default false, -- true = made by a database trigger, not typed by a user
  changes       jsonb       not null default '{}'::jsonb, -- { "field": {"old": .., "new": ..} }
  actor_uid     uuid,
  actor_name    text        not null default 'System',
  actor_role    text        not null default '',
  search_text   text generated always as (lower(record_label || ' ' || parent_label)) stored
);

create index if not exists change_logs_business_idx on public.change_logs (business_id, id desc);
create index if not exists change_logs_area_idx     on public.change_logs (business_id, area, id desc);
create index if not exists change_logs_record_idx   on public.change_logs (table_name, record_id);


-- ---------------------------------------------------------------------
-- 2. Who can read it: owner and admin only. Nobody can write from the app.
-- ---------------------------------------------------------------------
create or replace function public.change_log_businesses()
returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select m.business_id
  from public.business_members m
  where m.uid = auth.uid()
    and m.is_active = true
    and m.role_value::text in ('owner', 'admin');
$$;

-- The app asks this before it opens the screen.
create or replace function public.can_read_change_logs(p_business_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.change_log_businesses() b(id) where b.id = p_business_id
  );
$$;

alter table public.change_logs enable row level security;

drop policy if exists change_logs_read on public.change_logs;
create policy change_logs_read on public.change_logs
  for select to authenticated
  using (business_id in (select public.change_log_businesses()));

revoke all on public.change_logs from public, anon, authenticated;
grant select on public.change_logs to authenticated;

revoke all on function public.change_log_businesses()     from public, anon;
revoke all on function public.can_read_change_logs(uuid)  from public, anon;
grant execute on function public.change_log_businesses()    to authenticated;
grant execute on function public.can_read_change_logs(uuid) to authenticated;


-- ---------------------------------------------------------------------
-- 3. Small helpers used by the trigger
-- ---------------------------------------------------------------------

-- A readable name for a row: its number/code plus its name.
create or replace function public.change_log_label(r jsonb)
returns text
language plpgsql stable set search_path = ''
as $$
declare
  k text;
  v_number text;
  v_name text;
begin
  foreach k in array array['doc_number','invoice_number','po_number','grn_number','receipt_number',
                           'order_number','document_number','bill_number','number','code','table_no'] loop
    v_number := coalesce(v_number, nullif(btrim(r ->> k), ''));
  end loop;
  foreach k in array array['name','product_name','item_name','title','customer_name','vendor_name',
                           'description','label'] loop
    v_name := coalesce(v_name, nullif(btrim(r ->> k), ''));
  end loop;
  -- only when the row has no number and no name of its own
  if v_number is null and v_name is null then
    foreach k in array array['role_value','doc_type','document_type','entity_type','reference','email'] loop
      v_name := coalesce(v_name, nullif(btrim(r ->> k), ''));
    end loop;
  end if;
  return left(concat_ws(' - ', v_number, v_name), 200);
end;
$$;

-- Opens JSON settings so each setting is its own field:
--   print_prefs {"kitchen_paper_mm": 58}   ->  print_prefs.kitchen_paper_mm = 58
--   screens [{"..": "invoices", "canView": true}] ->  screens.invoices.canView = true
create or replace function public.change_log_flatten(r jsonb)
returns jsonb
language plpgsql stable set search_path = ''
as $$
declare
  result jsonb := '{}'::jsonb;
  k text;  v jsonb;
  k2 text; v2 jsonb;
  k3 text; v3 jsonb;
  item jsonb;
  item_name text;
begin
  for k, v in select * from jsonb_each(r) loop

    -- role_permissions.screens is saved as text that holds JSON
    if k = 'screens' and jsonb_typeof(v) = 'string' then
      begin
        v := (v #>> '{}')::jsonb;
      exception when others then
        null;  -- not JSON: keep the text
      end;
    end if;

    if jsonb_typeof(v) <> 'object' then
      result := result || jsonb_build_object(k, v);
      continue;
    end if;

    for k2, v2 in select * from jsonb_each(v) loop
      if k = 'screens' and jsonb_typeof(v2) = 'array' then
        -- one entry per permission switch
        for item in select * from jsonb_array_elements(v2) loop
          item_name := coalesce(item ->> 'screenKey', item ->> 'screen_key',
                                item ->> 'fieldKey',  item ->> 'field_key');
          if item_name is null then
            continue;
          end if;
          for k3, v3 in select * from jsonb_each(item) loop
            if jsonb_typeof(v3) = 'boolean' then
              result := result || jsonb_build_object(k2 || '.' || item_name || '.' || k3, v3);
            end if;
          end loop;
        end loop;
      else
        result := result || jsonb_build_object(k || '.' || k2, v2);
      end if;
    end loop;
  end loop;
  return result;
end;
$$;

-- Makes one value ready to store: hides secrets, shows a name instead of an id, cuts very long text.
create or replace function public.change_log_value(p_field text, v jsonb)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_table text;
  v_row jsonb;
  v_text text;
begin
  if v is null or v = 'null'::jsonb then
    return null;
  end if;

  if p_field ~* '(password|secret|token|api_key)' then
    return to_jsonb('(hidden)'::text);
  end if;

  v_table := case
    when p_field = 'customer_id'   then 'customers'
    when p_field = 'vendor_id'     then 'vendors'
    when p_field = 'tax_code_id'   then 'tax_codes'
    when p_field = 'gl_account_id' then 'gl_accounts'
    when p_field in ('product_id', 'item_id', 'component_id', 'component_product_id',
                     'item_product_id', 'bundle_product_id', 'bundle_main_product_id') then 'products'
  end;
  if v_table is not null and to_regclass('public.' || v_table) is not null then
    execute format('select to_jsonb(t) from public.%I t where t.id = $1::uuid', v_table)
      into v_row using v #>> '{}';
    if v_row is not null then
      return to_jsonb(coalesce(nullif(public.change_log_label(v_row), ''), v #>> '{}'));
    end if;
  end if;

  v_text := v #>> '{}';
  if length(v_text) > 500 then
    return to_jsonb(left(v_text, 500) || '...');
  end if;
  return v;
end;
$$;


-- ---------------------------------------------------------------------
-- 4. The trigger function (one function for every table)
--    Arguments: section, area, is_line ('true'/'false'), parent table, parent column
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

revoke all on function public.change_log_label(jsonb)       from public, anon, authenticated;
revoke all on function public.change_log_flatten(jsonb)     from public, anon, authenticated;
revoke all on function public.change_log_value(text, jsonb) from public, anon, authenticated;
revoke all on function public.write_change_log()            from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- 5. Switch the log on for each table
--    To log a new table later: add one line to the list, run this block again.
--    Tables that do not exist are skipped.
--    "00_change_log" sorts first, so the parent is logged before its lines go.
-- ---------------------------------------------------------------------
do $$
declare
  t record;
  v_parent_col text;
begin
  for t in
    select * from (values
      -- table                       section      area (tab)          line?   parent table
      ('invoices',                  'sales',     '@document_type',   false,  ''),
      ('invoice_items',             'sales',     '@document_type',   true,   'invoices'),
      ('payments',                  'sales',     'payments',         false,  'invoices'),
      ('eway_bills',                'sales',     'eway_bills',       false,  'invoices'),

      ('purchase_orders',           'purchases', 'purchase_orders',  false,  ''),
      ('purchase_order_items',      'purchases', 'purchase_orders',  true,   'purchase_orders'),
      ('purchase_order_costs',      'purchases', 'purchase_orders',  true,   'purchase_orders'),
      ('goods_receipts',            'purchases', 'goods_receipts',   false,  'purchase_orders'),
      ('goods_receipt_items',       'purchases', 'goods_receipts',   true,   'goods_receipts'),
      ('purchase_bills',            'purchases', 'purchase_bills',   false,  ''),
      ('purchase_bill_items',       'purchases', 'purchase_bills',   true,   'purchase_bills'),
      ('vendor_payments',           'purchases', 'vendor_payments',  false,  'vendors'),

      ('customers',                 'masters',   'customers',        false,  ''),
      ('vendors',                   'masters',   'vendors',          false,  ''),
      ('products',                  'masters',   'products',         false,  ''),
      ('product_components',        'masters',   'products',         true,   'products'),
      ('tax_codes',                 'masters',   'tax_codes',        false,  ''),
      ('gl_accounts',               'masters',   'gl_accounts',      false,  ''),

      ('businesses',                'admin',     'business',         false,  ''),
      ('business_members',          'admin',     'team',             false,  ''),
      ('business_invites',          'admin',     'team',             false,  ''),
      ('business_roles',            'admin',     'permissions',      false,  ''),
      ('role_permissions',          'admin',     'permissions',      false,  ''),
      ('document_number_ranges',    'admin',     'number_ranges',    false,  ''),
      ('document_number_counters',  'admin',     'number_ranges',    false,  ''),
      ('master_number_ranges',      'admin',     'number_ranges',    false,  ''),
      ('invoice_templates',         'admin',     'print_designs',    false,  ''),
      ('restaurant_tables',         'admin',     'tables',           false,  '')
    ) as x(table_name, section, area, is_line, parent_table)
  loop
    if to_regclass('public.' || t.table_name) is null then
      raise notice 'skipped, table not found: %', t.table_name;
      continue;
    end if;

    -- find the column that points to the parent (from the foreign key, not guessed)
    v_parent_col := '';
    if t.parent_table <> '' and to_regclass('public.' || t.parent_table) is not null then
      select a.attname into v_parent_col
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.contype = 'f'
        and array_length(c.conkey, 1) = 1
        and c.conrelid  = to_regclass('public.' || t.table_name)
        and c.confrelid = to_regclass('public.' || t.parent_table)
      order by (a.attname like '%bundle%') desc, a.attnum
      limit 1;
      v_parent_col := coalesce(v_parent_col, '');
    end if;

    execute format('drop trigger if exists "00_change_log" on public.%I', t.table_name);
    execute format(
      'create trigger "00_change_log" after %s on public.%I for each row
         execute function public.write_change_log(%L, %L, %L, %L, %L)',
      -- a new counter row appears by itself with the first document, so log only changes there
      case when t.table_name = 'document_number_counters' then 'update'
           else 'insert or update or delete' end,
      t.table_name, t.section, t.area, t.is_line::text,
      case when v_parent_col = '' then '' else t.parent_table end, v_parent_col);
  end loop;
end;
$$;

notify pgrst, 'reload schema';


-- ---------------------------------------------------------------------
-- 6. CHECK (the last result is what the SQL editor shows)
--    logged          = trigger is on
--    NO BUSINESS     = trigger is on, but it cannot find the business: tell Claude
--    not logged      = table has a business_id but is not in the list above
-- ---------------------------------------------------------------------
select
  c.relname as table_name,
  case
    when tr.oid is null then 'not logged'
    when c.relname <> 'businesses'
         and not exists (select 1 from pg_attribute a where a.attrelid = c.oid
                         and a.attname = 'business_id' and not a.attisdropped)
         and split_part(encode(tr.tgargs, 'escape'), '\000', 5) = '' then 'NO BUSINESS'
    else 'logged'
  end as change_log,
  split_part(encode(tr.tgargs, 'escape'), '\000', 1) as section,
  split_part(encode(tr.tgargs, 'escape'), '\000', 2) as area,
  split_part(encode(tr.tgargs, 'escape'), '\000', 5) as parent_column
from pg_class c
join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
left join pg_trigger tr on tr.tgrelid = c.oid and tr.tgname = '00_change_log'
where c.relkind = 'r'
  and c.relname <> 'change_logs'
  and (tr.oid is not null
       or exists (select 1 from pg_attribute a where a.attrelid = c.oid
                  and a.attname = 'business_id' and not a.attisdropped))
order by 2, 3, 1;
