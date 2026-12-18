-- Extra email domains for a company. A sign-up from an extra domain joins that company
-- instead of creating a new pending one. Example: remote staff on hatcollective.com join HAT (team-hat.com).
-- Applied to the live database 2026-12-18.

create table if not exists public.company_domains (
  domain extensions.citext primary key,
  company_id uuid not null references public.companies(id) on delete cascade
);
alter table public.company_domains enable row level security;
-- No policies: only security-definer functions (sign-up trigger) read it.

-- Move anyone who already signed up on the extra domain into HAT, and drop the stray pending company.
do $$
declare hat uuid := (select id from public.companies where email_domain = 'team-hat.com');
begin
  insert into public.company_domains(domain, company_id) values ('hatcollective.com', hat) on conflict (domain) do update set company_id = excluded.company_id;
  update public.profiles set company_id = hat, role = case when role = 'company_admin' then 'member' else role end
    where company_id in (select id from public.companies where email_domain = 'hatcollective.com');
  delete from public.companies where email_domain = 'hatcollective.com';
end $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  dom text := lower(split_part(new.email, '@', 2));
  comp_id uuid;
  comp_kind text;
  is_new boolean := false;
  is_vendor boolean := lower(coalesce(new.raw_user_meta_data->>'account_type', '')) = 'vendor';
  uname text := nullif(trim(new.raw_user_meta_data->>'username'), '');
  cname text := nullif(trim(new.raw_user_meta_data->>'company'), '');
  base text;
  n int := 1;
begin
  if exists (select 1 from public.blocked_domains where domain = dom::extensions.citext) then
    raise exception 'Please sign up with your company email address, not a personal one.';
  end if;

  if uname is null then
    base := left(regexp_replace(split_part(new.email, '@', 1), '[^A-Za-z0-9._-]', '', 'g'), 36);
    if char_length(base) < 3 then base := base || 'user'; end if;
    uname := base;
    while exists (select 1 from public.profiles where username = uname::extensions.citext) loop
      n := n + 1; uname := base || n;
    end loop;
  end if;

  select id, kind into comp_id, comp_kind from public.companies where email_domain = dom::extensions.citext;
  if comp_id is null then
    select c.id, c.kind into comp_id, comp_kind from public.company_domains d
      join public.companies c on c.id = d.company_id where d.domain = dom::extensions.citext;
  end if;
  if comp_id is null then
    comp_kind := case when is_vendor then 'vendor' else 'customer' end;
    insert into public.companies(name, email_domain, kind)
      values (coalesce(cname, initcap(split_part(dom, '.', 1))), dom, comp_kind) returning id into comp_id;
    is_new := true;
  elsif is_vendor and comp_kind <> 'vendor' then
    raise exception 'That email domain is already registered as a HAT company, not a vendor. Contact HAT packaging engineering.';
  end if;

  insert into public.profiles(id, username, email, company_id, role)
  values (new.id, uname, new.email, comp_id,
    case when comp_kind = 'vendor' then 'vendor' when is_new then 'company_admin' else 'member' end);
  return new;
end $$;
