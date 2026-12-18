-- =====================================================================
-- TradeFlow – fill missing name / email on team members (2026-12-18)
-- Why: members who joined with an invite code had an empty name/email.
-- The app then could not read the member, did not know the role, and a
-- waiter saw only Home. The app now tolerates it; this fills the gaps.
-- Run on DEV in the SQL Editor. Safe to run more than once.
-- =====================================================================
do $$
declare
  name_col text;
begin
  -- users.name or users.full_name (G-03: real column not confirmed)
  select column_name into name_col
  from information_schema.columns
  where table_schema = 'public' and table_name = 'users'
    and column_name in ('name', 'full_name')
  order by case column_name when 'name' then 1 else 2 end
  limit 1;

  if name_col is not null then
    execute format(
      'update public.business_members m
          set name = coalesce(nullif(m.name, ''''), u.%I)
         from public.users u
        where u.id = m.uid and (m.name is null or m.name = '''')', name_col);
  end if;

  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'users'
               and column_name = 'email') then
    execute
      'update public.business_members m
          set email = coalesce(nullif(m.email, ''''), u.email)
         from public.users u
        where u.id = m.uid and (m.email is null or m.email = '''')';
  end if;

  update public.business_members set joined_at = now() where joined_at is null;
end $$;

-- Check: every member should now have a name, email and role
select uid, name, email, role_value, is_active, joined_at
from public.business_members
order by joined_at desc;
