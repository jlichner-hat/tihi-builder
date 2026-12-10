-- Shipment builder: saved shipments. An operator chooses to save the builder's current setup
-- (items, pallets, settings, load mode, truck or container) under a name, and can reopen, change,
-- re-save or delete it later. Saved shipments are shared by everyone in the company.
-- Anyone in the company can open and save new ones. Only the person who saved a shipment, or a
-- Packaging engineer / Admin (and site admins), can overwrite or delete it.
-- For an existing database, run this file once in the SQL Editor of the site's Supabase project.

create table if not exists public.saved_shipments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  data jsonb not null,
  created_by uuid references auth.users(id) on delete set null,
  created_by_name text,
  updated_by uuid references auth.users(id) on delete set null,
  updated_by_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists saved_shipments_company_name on public.saved_shipments (company_id, lower(name));
create index if not exists saved_shipments_created_by on public.saved_shipments (created_by);
create index if not exists saved_shipments_updated_by on public.saved_shipments (updated_by);

alter table public.saved_shipments enable row level security;

drop policy if exists "saved shipments read" on public.saved_shipments;
create policy "saved shipments read" on public.saved_shipments for select to authenticated
  using (company_id = (select public.my_company_id()));
drop policy if exists "saved shipments insert" on public.saved_shipments;
create policy "saved shipments insert" on public.saved_shipments for insert to authenticated
  with check (company_id = (select public.my_company_id()) and created_by = (select auth.uid()));
drop policy if exists "saved shipments update" on public.saved_shipments;
create policy "saved shipments update" on public.saved_shipments for update to authenticated
  using (company_id = (select public.my_company_id())
    and (created_by = (select auth.uid()) or (select public.can_manage_items())))
  with check (company_id = (select public.my_company_id()));
drop policy if exists "saved shipments delete" on public.saved_shipments;
create policy "saved shipments delete" on public.saved_shipments for delete to authenticated
  using (company_id = (select public.my_company_id())
    and (created_by = (select auth.uid()) or (select public.can_manage_items())));

grant select, insert, update, delete on public.saved_shipments to authenticated;
