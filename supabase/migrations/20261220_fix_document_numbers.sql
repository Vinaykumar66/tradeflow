-- ============================================================================
-- 20261220_fix_document_numbers.sql
-- Fixes "there is no unique or exclusion constraint matching the ON CONFLICT
-- specification" (42P10) when saving a Sales Order, Quotation, Proforma,
-- Estimate or Credit note.
--
-- Cause: get_next_document_number() still used ON CONFLICT (business_id,
-- document_type), but since 2026-12-05 the key of document_number_counters
-- is (business_id, document_type, period_key) – G-04. Tax invoices were not
-- affected (they use get_next_invoice_number).
--
-- Fix: same name and parameters (no Dart change), right conflict key.
--   • continues an existing counter row of that document type (keeps its
--     numbers going), otherwise starts one with period_key 'ALL'
--   • NEW: refuses callers who are not members of the business (the old
--     SECURITY DEFINER function had no check)
-- Also: refresh_so_status() puts a SO back to 'draft' (not 'open') when its
-- invoices are deleted, so it can be edited again (only drafts can be).
-- Run on DEV. Safe to run twice. Add to the first prod setup list.
-- ============================================================================
begin;

-- ↓↓ [kept from before] old body
-- BEGIN
--   INSERT INTO public.document_number_counters (business_id, document_type, prefix)
--   VALUES (p_business_id, p_document_type, p_default_prefix)
--   ON CONFLICT (business_id, document_type) DO NOTHING;
--   UPDATE public.document_number_counters
--   SET next_number = next_number + 1
--   WHERE business_id = p_business_id AND document_type = p_document_type
--   RETURNING next_number - 1 INTO v_num;
--   RETURN v_num;
-- END;
-- ↑↑ [kept from before] end
create or replace function public.get_next_document_number(
    p_business_id uuid, p_document_type text, p_default_prefix text)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_num int;
  v_period text;
begin
  if not exists (select 1 from public.business_members
                  where uid = auth.uid() and business_id = p_business_id and is_active) then
    raise exception 'Not a member of this business';
  end if;

  -- an existing counter of this type keeps counting (highest one, if several)
  select period_key into v_period
    from public.document_number_counters
   where business_id = p_business_id and document_type = p_document_type
   order by next_number desc
   limit 1;
  v_period := coalesce(v_period, 'ALL');

  insert into public.document_number_counters
         (business_id, document_type, period_key, prefix, next_number)
  values (p_business_id, p_document_type, v_period, p_default_prefix, 2)
  on conflict (business_id, document_type, period_key)
  do update set next_number = document_number_counters.next_number + 1
  returning next_number - 1 into v_num;

  return v_num;
end;
$function$;

-- SO back to draft when all its invoices are gone (was 'open')
create or replace function public.refresh_so_status(p_so uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare v_status text; v_lines int; v_full int; v_any int;
begin
  select status into v_status from invoices
   where id = p_so and document_type = 'sales_order';
  if v_status is null or v_status = 'cancelled' then return; end if;

  select count(*),
         count(*) filter (where invoiced_qty >= quantity),
         count(*) filter (where invoiced_qty > 0)
    into v_lines, v_full, v_any
    from invoice_items where invoice_id = p_so;

  update invoices set
    status = case
      when v_lines > 0 and v_full = v_lines then 'converted'
      when v_any > 0 then 'partial'
      -- [kept from before] when v_status in ('partial','converted') then 'open'
      when v_status in ('partial','converted','open') then 'draft'
      else v_status end,
    updated_at = now()
  where id = p_so;
end $$;

commit;

-- CHECK (run as yourself in the app, or here – should return 1, then 2 …
-- only works for a business you are a member of; in the SQL editor
-- auth.uid() is empty, so test it by saving a Quotation in the app instead)
