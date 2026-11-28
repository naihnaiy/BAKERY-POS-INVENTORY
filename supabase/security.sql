-- ============================================================================
-- Bakery POS — access rules (run once in Supabase → SQL Editor)
--
-- Runs as ONE transaction: if anything fails, nothing is changed.
--
-- Result:
--   * Not-logged-in visitors (anon): no access to any table or function.
--   * Each bakery (owner + their staff) only ever sees its own rows.
--   * Owner / manager: full control of their bakery's data.
--   * Cashier / baker / helper: read products, production, sales, stock log;
--     create sales ONLY through process_checkout; cannot edit prices/stock,
--     cannot edit/delete sales, cannot see other staff (or their PINs).
--   * Deactivated staff: see nothing except their own profile.
-- ============================================================================
begin;

-- ── 1. Helper functions (run as definer so policies never recurse) ─────────
create or replace function public.my_owner_id() returns uuid
language sql stable security definer set search_path = public as $$
  select case when p.role::text = 'owner' then p.id else p.owner_id end
  from public.profiles p
  where p.id = auth.uid() and coalesce(p.is_active, true)
$$;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select p.role::text from public.profiles p
  where p.id = auth.uid() and coalesce(p.is_active, true)
$$;

create or replace function public.is_manager() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('owner', 'manager'), false)
$$;

create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() = 'owner', false)
$$;

-- Stamps every new row with the caller's bakery, whatever the app sends.
-- (Service-role inserts, e.g. the staff Edge Function, are left as sent.)
create or replace function public.set_owner_id() returns trigger
language plpgsql security definer set search_path = public as $$
declare o uuid := public.my_owner_id();
begin
  if o is not null then new.owner_id := o; end if;
  return new;
end $$;

-- ── 2. Give sales and production records an owner (bakery) ─────────────────
alter table public.transactions       add column if not exists owner_id uuid;
alter table public.production_records add column if not exists owner_id uuid;

-- Sales: owner of the products sold in them…
update public.transactions t set owner_id = s.owner_id
from (
  select distinct on (ti.transaction_id) ti.transaction_id, p.owner_id
  from public.transaction_items ti
  join public.products p on p.id = ti.product_id
  where p.owner_id is not null
  order by ti.transaction_id
) s
where t.id = s.transaction_id and t.owner_id is null;
-- …otherwise the bakery of the cashier who made them (if the name is unique).
update public.transactions t
set owner_id = case when pr.role::text = 'owner' then pr.id else pr.owner_id end
from public.profiles pr
where t.owner_id is null
  and pr.full_name = t.cashier_name
  and (select count(*) from public.profiles x where x.full_name = t.cashier_name) = 1;

-- Production: owner of the product, else of a uniquely-named product.
update public.production_records r set owner_id = p.owner_id
from public.products p
where r.owner_id is null and p.id = r.product_id;
update public.production_records r set owner_id = p.owner_id
from public.products p
where r.owner_id is null and p.name = r.product_name
  and (select count(*) from public.products x where x.name = r.product_name) = 1;

-- Stock adjustments missing an owner: owner of the product.
update public.product_stock_adjustments a set owner_id = p.owner_id
from public.products p
where a.owner_id is null and p.id = a.product_id;

-- ── 3. Auto-stamp owner_id on insert ───────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array[
    'products','categories','transactions','production_records',
    'product_stock_adjustments','expense_categories','expenses',
    'material_categories','raw_materials','daily_reports',
    'ai_chat_history','recipes_v2'
  ] loop
    execute format('drop trigger if exists trg_set_owner_id on public.%I', t);
    execute format(
      'create trigger trg_set_owner_id before insert on public.%I
         for each row execute function public.set_owner_id()', t);
  end loop;
end $$;

-- ── 4. Turn on RLS everywhere and remove every old policy ──────────────────
do $$
declare t text; r record;
begin
  foreach t in array array[
    'profiles','products','categories','transactions','transaction_items',
    'production_records','product_stock_adjustments','expense_categories',
    'expenses','material_categories','raw_materials',
    'material_stock_movements','daily_reports','ai_chat_history','recipes_v2'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    for r in select policyname from pg_policies
             where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', r.policyname, t);
    end loop;
  end loop;
end $$;

-- ── 5. New policies ────────────────────────────────────────────────────────
-- profiles: everyone reads their own row; owner/manager read their bakery.
create policy "profiles: read own or bakery (managers)" on public.profiles
  for select to authenticated
  using (id = auth.uid()
         or (public.is_manager()
             and (id = public.my_owner_id() or owner_id = public.my_owner_id())));
-- owner/manager edit staff in their bakery (not themselves, can't make owners).
create policy "profiles: managers edit staff" on public.profiles
  for update to authenticated
  using (public.is_manager() and owner_id = public.my_owner_id() and id <> auth.uid())
  with check (owner_id = public.my_owner_id() and role::text <> 'owner');
create policy "profiles: owner deletes staff" on public.profiles
  for delete to authenticated
  using (public.is_owner() and owner_id = public.my_owner_id() and id <> auth.uid());
-- (no insert policy: staff are created by the Edge Function / auth trigger)

-- products: whole bakery reads; owner/manager write.
create policy "products: bakery reads" on public.products
  for select to authenticated using (owner_id = public.my_owner_id());
create policy "products: managers insert" on public.products
  for insert to authenticated
  with check (public.is_manager() and owner_id = public.my_owner_id());
create policy "products: managers update" on public.products
  for update to authenticated
  using (public.is_manager() and owner_id = public.my_owner_id())
  with check (owner_id = public.my_owner_id());
create policy "products: managers delete" on public.products
  for delete to authenticated
  using (public.is_manager() and owner_id = public.my_owner_id());

-- sales: bakery reads; created only via process_checkout; never edited/deleted.
create policy "transactions: bakery reads" on public.transactions
  for select to authenticated using (owner_id = public.my_owner_id());
create policy "transaction_items: bakery reads" on public.transaction_items
  for select to authenticated
  using (exists (select 1 from public.transactions t
                 where t.id = transaction_id and t.owner_id = public.my_owner_id()));

-- production + stock log: bakery reads; owner/manager write.
create policy "production: bakery reads" on public.production_records
  for select to authenticated using (owner_id = public.my_owner_id());
create policy "production: managers write" on public.production_records
  for all to authenticated
  using (public.is_manager() and owner_id = public.my_owner_id())
  with check (public.is_manager() and owner_id = public.my_owner_id());

create policy "stock adjustments: bakery reads" on public.product_stock_adjustments
  for select to authenticated using (owner_id = public.my_owner_id());
create policy "stock adjustments: managers write" on public.product_stock_adjustments
  for all to authenticated
  using (public.is_manager() and owner_id = public.my_owner_id())
  with check (public.is_manager() and owner_id = public.my_owner_id());

-- owner/manager-only areas.
do $$
declare t text;
begin
  foreach t in array array[
    'categories','expense_categories','expenses','material_categories',
    'raw_materials','daily_reports','ai_chat_history','recipes_v2'
  ] loop
    execute format(
      'create policy "managers only" on public.%I for all to authenticated
         using (public.is_manager() and owner_id = public.my_owner_id())
         with check (public.is_manager() and owner_id = public.my_owner_id())', t);
  end loop;
end $$;

-- material movements (no owner_id): via the material's bakery.
create policy "material movements: managers read" on public.material_stock_movements
  for select to authenticated
  using (public.is_manager() and exists (
    select 1 from public.raw_materials m
    where m.id = raw_material_id and m.owner_id = public.my_owner_id()));
create policy "material movements: managers insert" on public.material_stock_movements
  for insert to authenticated
  with check (public.is_manager() and exists (
    select 1 from public.raw_materials m
    where m.id = raw_material_id and m.owner_id = public.my_owner_id()));

-- Dashboard view: respect the rules above (only your bakery's totals).
alter view public.v_dashboard_today set (security_invoker = true);

-- ── 6. Privileges ──────────────────────────────────────────────────────────
-- Not-logged-in visitors: nothing at all.
revoke all on all tables    in schema public from anon;
revoke all on all sequences in schema public from anon;
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;

-- Functions: nobody by default; then only what the app needs.
revoke execute on all functions in schema public from public, anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon;
grant execute on function public.my_owner_id()       to authenticated;
grant execute on function public.my_role()           to authenticated;
grant execute on function public.is_manager()        to authenticated;
grant execute on function public.is_owner()          to authenticated;
grant execute on function public.current_user_role() to authenticated;
grant execute on function public.process_checkout(uuid, numeric, numeric, numeric, text, text, text, numeric, text) to authenticated;
grant execute on function public.adjust_stock(uuid, integer) to authenticated;
-- Deliberately NOT granted (unused by the app, and unsafe if public):
--   create_staff_account, get_staff_with_email, decrement_stock,
--   adjust_material_stock, process_production, update_staff_role

commit;

notify pgrst, 'reload schema';

-- ── 7. Report: rows that couldn't be matched to a bakery (hidden until fixed)
select 'products without owner'           as check_name, count(*) from public.products           where owner_id is null
union all
select 'sales without owner',                         count(*) from public.transactions       where owner_id is null
union all
select 'production records without owner',            count(*) from public.production_records where owner_id is null
union all
select 'staff without owner',                         count(*) from public.profiles           where role::text <> 'owner' and owner_id is null;
