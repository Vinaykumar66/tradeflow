-- Help chat: topics and words that can be changed without an app update.
-- The app can only read them. You change them in the Supabase dashboard.
-- Safe to run more than once.

create table if not exists public.help_topics (
  id            text primary key check (id ~ '^[a-z0-9_]+$'),
  area          text not null default 'general',  -- only for your own sorting
  title         text not null check (btrim(title) <> ''),
  about         text[] not null default '{}',
  ask           text[] not null check (cardinality(ask) > 0),
  answer        text not null check (btrim(answer) <> ''),
  steps         text[] not null default '{}',
  tip           text not null default '',
  open_tab      text not null default '' check (open_tab in (
                  '', 'dashboard', 'catalog', 'inventory', 'customers',
                  'vendors', 'invoices', 'reports', 'purchases', 'admin',
                  'kot', 'purchaseOrders', 'salesOrders', 'goodsReceipts',
                  'gstReports', 'staffReport')),
  next_ids      text[] not null default '{}',
  is_workaround boolean not null default false,
  is_active     boolean not null default true,    -- false = hidden in the app
  updated_at    timestamptz not null default now()
);

-- Extra words: 'wholesaler' means 'vendor'. More than one word is fine too.
create table if not exists public.help_words (
  word       text primary key check (word = lower(btrim(word)) and word <> ''),
  means      text not null check (means = lower(btrim(means)) and means <> ''),
  is_active  boolean not null default true,
  updated_at timestamptz not null default now()
);

create index if not exists help_topics_updated_idx on public.help_topics (updated_at);
create index if not exists help_words_updated_idx on public.help_words (updated_at);

-- The app asks for rows changed since its last visit. So every change needs
-- a new time, and a row is hidden (is_active = false) instead of deleted.
create or replace function public.help_content_changed()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'Do not delete help rows. Set is_active = false instead';
  end if;
  new.updated_at := clock_timestamp();
  return new;
end;
$$;

drop trigger if exists help_topics_changed on public.help_topics;
create trigger help_topics_changed
  before insert or update or delete on public.help_topics
  for each row execute function public.help_content_changed();

drop trigger if exists help_words_changed on public.help_words;
create trigger help_words_changed
  before insert or update or delete on public.help_words
  for each row execute function public.help_content_changed();

-- Every logged-in user may read, nobody may write from the app.
alter table public.help_topics enable row level security;
alter table public.help_words enable row level security;
revoke all on public.help_topics, public.help_words from anon, authenticated;
grant select on public.help_topics, public.help_words to authenticated;

drop policy if exists help_topics_read on public.help_topics;
create policy help_topics_read on public.help_topics
  for select to authenticated using (true);

drop policy if exists help_words_read on public.help_words;
create policy help_words_read on public.help_words
  for select to authenticated using (true);

notify pgrst, 'reload schema';

-- CHECK: must show can_read = true, can_write = false
select has_table_privilege('authenticated', 'public.help_topics', 'select') as can_read,
       has_table_privilege('authenticated', 'public.help_topics', 'insert, update, delete') as can_write;
