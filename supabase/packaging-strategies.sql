-- Packaging strategies tab: saved info per item and per packaging material, plus the deck data.
-- One row per document, the same shape the tab was first built on:
--   col 'items', slug = item slug      -> ista, reports, images, hero, tihi, sz, pk, custom
--   col 'parts', slug = part digits    -> specs, images
--   col 'meta',  slug = 'deck'         -> base (SKUs read from the PowerPoint decks), how, extra
-- The deck data is kept in the database, not in index.html, because the site's repo is public.
-- Everyone in the company (not vendors) can read. Packaging engineers, Admins and site admins can write.
-- Files (test reports, spec sheets, images) go in the private storage bucket 'pkgstrat',
-- under <company_id>/<id>.
-- Run once in the SQL Editor of the site's Supabase project.

create table if not exists public.pkg_docs (
  company_id uuid not null references public.companies(id) on delete cascade,
  col text not null check (col in ('items','parts','meta')),
  slug text not null check (char_length(slug) between 1 and 200),
  data jsonb not null default '{}'::jsonb,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (company_id, col, slug)
);
create index if not exists pkg_docs_updated_by on public.pkg_docs (updated_by);

alter table public.pkg_docs enable row level security;

drop policy if exists "pkg docs read" on public.pkg_docs;
create policy "pkg docs read" on public.pkg_docs for select to authenticated
  using (company_id = (select public.my_company_id()) and not (select public.is_vendor()));
drop policy if exists "pkg docs insert" on public.pkg_docs;
create policy "pkg docs insert" on public.pkg_docs for insert to authenticated
  with check (company_id = (select public.my_company_id()) and (select public.can_manage_items()));
drop policy if exists "pkg docs update" on public.pkg_docs;
create policy "pkg docs update" on public.pkg_docs for update to authenticated
  using (company_id = (select public.my_company_id()) and (select public.can_manage_items()))
  with check (company_id = (select public.my_company_id()));
drop policy if exists "pkg docs delete" on public.pkg_docs;
create policy "pkg docs delete" on public.pkg_docs for delete to authenticated
  using (company_id = (select public.my_company_id()) and (select public.can_manage_items()));

grant select, insert, update, delete on public.pkg_docs to authenticated;

-- Storage for uploaded files (private; the page shows them through short-lived signed links)
insert into storage.buckets (id, name, public, file_size_limit)
values ('pkgstrat', 'pkgstrat', false, 52428800)
on conflict (id) do nothing;

drop policy if exists "pkgstrat read" on storage.objects;
create policy "pkgstrat read" on storage.objects for select to authenticated
  using (bucket_id = 'pkgstrat'
    and (storage.foldername(name))[1] = (select public.my_company_id())::text
    and not (select public.is_vendor()));
drop policy if exists "pkgstrat insert" on storage.objects;
create policy "pkgstrat insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'pkgstrat'
    and (storage.foldername(name))[1] = (select public.my_company_id())::text
    and (select public.can_manage_items()));
drop policy if exists "pkgstrat delete" on storage.objects;
create policy "pkgstrat delete" on storage.objects for delete to authenticated
  using (bucket_id = 'pkgstrat'
    and (storage.foldername(name))[1] = (select public.my_company_id())::text
    and (select public.can_manage_items()));
