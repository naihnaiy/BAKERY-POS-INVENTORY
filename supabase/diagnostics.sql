-- READ-ONLY. Lists the current security setup so the access rules can be
-- written to match it. Changes nothing. Run in Supabase → SQL Editor and
-- copy the whole result (one column, "info").

with t as (
  select c.relname as tbl, c.relrowsecurity as rls, c.relkind
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','v')
)
select info from (
  -- 1. tables/views, RLS on?, which have owner_id
  select 1 as s, format('TABLE %s | kind=%s | rls=%s | owner_id=%s | cols=%s',
      t.tbl, t.relkind, t.rls,
      exists (select 1 from information_schema.columns ic
              where ic.table_schema='public' and ic.table_name=t.tbl and ic.column_name='owner_id'),
      (select string_agg(column_name, ',' order by ordinal_position)
         from information_schema.columns ic
        where ic.table_schema='public' and ic.table_name=t.tbl)) as info
  from t
  union all
  -- 2. existing policies
  select 2, format('POLICY %s | %s | cmd=%s | roles=%s | permissive=%s | using=%s | check=%s',
      tablename, policyname, cmd, roles, permissive, qual, with_check)
  from pg_policies where schemaname = 'public'
  union all
  -- 3. functions: security definer or invoker?
  select 3, format('FUNC %s(%s) | security_definer=%s | returns=%s',
      p.proname, pg_get_function_identity_arguments(p.oid), p.prosecdef,
      pg_get_function_result(p.oid))
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
  union all
  -- 4. triggers on public tables
  select 4, format('TRIGGER %s on %s -> %s (security_definer=%s)',
      tg.tgname, c.relname, p.proname, p.prosecdef)
  from pg_trigger tg
  join pg_class c on c.oid = tg.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  join pg_proc p on p.oid = tg.tgfoid
  where n.nspname = 'public' and not tg.tgisinternal
  union all
  -- 5. views: do they run as the caller (security_invoker)?
  select 5, format('VIEW %s | options=%s', c.relname, c.reloptions)
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'v'
  union all
  -- 6. how many profiles per role / owners
  select 6, format('ROLES %s = %s', role, count(*)) from public.profiles group by role
) x
order by s, info;
