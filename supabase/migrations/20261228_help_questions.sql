-- Questions the help chat could not answer.
-- Users can only ADD a question, through ask_help_question().
-- Nobody can read the table from the app; you read it in the Supabase
-- dashboard. Safe to run more than once.

create table if not exists public.help_questions (
  id            uuid primary key default gen_random_uuid(),
  business_id   uuid references public.businesses(id) on delete cascade,
  asked_by      uuid references auth.users(id) on delete set null,
  question      text not null check (char_length(question) <= 500),
  question_key  text not null,              -- same question, simplified
  reason        text not null check (reason in ('no_answer', 'not_helpful')),
  topic_shown   text not null default '',   -- topic id the chat answered with
  times_asked   integer not null default 1,
  status        text not null default 'new'
                check (status in ('new', 'answered', 'ignored')),
  created_at    timestamptz not null default now(),
  last_asked_at timestamptz not null default now()
);

-- One row per user and question. Asking again only counts up.
create unique index if not exists help_questions_user_question_uidx
  on public.help_questions (asked_by, question_key);

create index if not exists help_questions_status_idx
  on public.help_questions (status, last_asked_at desc);

-- No policies on purpose: the app can't read or write the table directly.
alter table public.help_questions enable row level security;
revoke all on public.help_questions from anon, authenticated;

create or replace function public.ask_help_question(
  p_question    text,
  p_reason      text,
  p_topic_shown text default '',
  p_business_id uuid default null
) returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user     uuid := auth.uid();
  v_question text := left(btrim(p_question), 500);
  v_key      text;
  v_business uuid;
begin
  if v_user is null then
    raise exception 'Please log in first';
  end if;

  -- 'How do I archive?' and 'how do i  archive' are the same question
  v_key := btrim(regexp_replace(lower(v_question), '[[:space:][:punct:]]+', ' ', 'g'));
  if coalesce(v_key, '') = '' then
    raise exception 'The question is empty';
  end if;

  -- Keep the business only if the user really belongs to it
  select m.business_id into v_business
    from public.business_members m
   where m.business_id = p_business_id
     and m.uid = v_user
     and m.is_active = true
   limit 1;

  -- At most 30 different questions per user and day
  if (select count(*) from public.help_questions q
       where q.asked_by = v_user
         and q.question_key <> v_key
         and q.created_at > now() - interval '1 day') >= 30 then
    return 'limit';
  end if;

  insert into public.help_questions
    (business_id, asked_by, question, question_key, reason, topic_shown)
  values
    (v_business, v_user, v_question, v_key, p_reason,
     left(coalesce(p_topic_shown, ''), 100))
  on conflict (asked_by, question_key) do update
     set times_asked   = public.help_questions.times_asked + 1,
         last_asked_at = now(),
         reason        = excluded.reason,
         topic_shown   = excluded.topic_shown,
         -- asked again after you answered it: it needs another look
         status = case when public.help_questions.status = 'answered'
                       then 'new' else public.help_questions.status end;
  return 'saved';
end;
$$;

revoke all on function public.ask_help_question(text, text, text, uuid) from public, anon;
grant execute on function public.ask_help_question(text, text, text, uuid) to authenticated;

notify pgrst, 'reload schema';

-- CHECK: must show app_can_read = false, app_can_ask = true
select has_table_privilege('authenticated', 'public.help_questions', 'select') as app_can_read,
       has_function_privilege('authenticated', 'public.ask_help_question(text, text, text, uuid)', 'execute') as app_can_ask;
