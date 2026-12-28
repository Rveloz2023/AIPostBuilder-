-- AI Post Builder, hosted version: core tables. Every table has row-level security on.
-- Owner = Rafael's side. Customer = a signed-in member of one business. Signed-out visitors get nothing.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;
-- The built-in grant to PUBLIC can only be removed for all schemas at once.
alter default privileges for role postgres revoke execute on functions from public;

create schema private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table private.owners (
  user_id uuid primary key references auth.users on delete cascade
);

create table public.businesses (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 120),
  does text not null default '' check (length(does) <= 1000),
  place text not null default '' check (length(place) <= 200),
  serves text not null default '' check (length(serves) <= 300),
  facts text not null default '' check (length(facts) <= 8000),
  link text not null default '' check (link = '' or (length(link) <= 300 and link ~* '^https?://[^\s@]+$')),
  language text not null default 'English' check (language in ('English', 'Spanish', 'Both')),
  time_zone text not null default 'America/New_York' check (length(time_zone) <= 60),
  company_email text not null default '' check (length(company_email) <= 254),
  approval_email text not null default '' check (length(approval_email) <= 254),
  approval_email_confirmed_at timestamptz,
  regulated boolean not null default false,
  -- Every business starts on manual.
  posting_mode text not null default 'manual' check (posting_mode in ('manual', 'automatic')),
  posting_mode_since timestamptz,
  created_at timestamptz not null default now(),
  -- Automatic is locked. Drop this only after the documents are final and signed, and Rafael approves a first real test.
  constraint automatic_is_locked check (posting_mode = 'manual')
);

create table public.members (
  business_id uuid not null references public.businesses on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  created_at timestamptz not null default now(),
  primary key (business_id, user_id)
);
create index members_user on public.members (user_id);

create table public.weeks (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses on delete cascade,
  topic text not null check (length(btrim(topic)) between 3 and 300),
  news text not null default '' check (length(news) <= 4000),
  starts_on date not null,
  created_at timestamptz not null default now(),
  unique (id, business_id)
);
create index weeks_business on public.weeks (business_id);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  week_id uuid not null,
  business_id uuid not null,
  position smallint not null check (position between 1 and 5),
  body text not null check (length(btrim(body)) between 1 and 300),
  image_path text not null default '' check (length(image_path) <= 500),
  image_alt text not null default '' check (length(image_alt) <= 300),
  post_at timestamptz,
  approved_at timestamptz,
  approved_by text not null default '' check (approved_by in ('', 'customer', 'owner', 'sunday_rule')),
  unique (week_id, position),
  -- A post always belongs to the same business as its week.
  foreign key (week_id, business_id) references public.weeks (id, business_id) on delete cascade
);
create index posts_week on public.posts (week_id, business_id);
create index posts_business on public.posts (business_id);

create table public.requests (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses on delete cascade,
  kind text not null check (length(btrim(kind)) between 1 and 60),
  details text not null check (length(btrim(details)) between 3 and 3000),
  status text not null default 'new' check (status in ('new', 'working', 'done')),
  created_by uuid default auth.uid() references auth.users on delete set null,
  created_at timestamptz not null default now()
);
create index requests_business on public.requests (business_id);
create index requests_created_by on public.requests (created_by);

-- Signed documents are written only by the server and are kept when a business is deleted.
create table public.signatures (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references public.businesses on delete set null,
  business_name text not null,
  document text not null,
  version integer not null,
  signed_text text not null,
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  signer_name text not null,
  signer_email text not null,
  signed_at timestamptz not null default now()
);
create index signatures_business on public.signatures (business_id);

create function private.is_owner() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from private.owners where user_id = (select auth.uid())) $$;

create function private.my_businesses() returns setof uuid
language sql stable security definer set search_path = ''
as $$ select business_id from public.members where user_id = (select auth.uid()) $$;

revoke all on function private.is_owner(), private.my_businesses() from public, anon;
grant execute on function private.is_owner(), private.my_businesses() to authenticated;

alter table private.owners enable row level security;
alter table public.businesses enable row level security;
alter table public.members enable row level security;
alter table public.weeks enable row level security;
alter table public.posts enable row level security;
alter table public.requests enable row level security;
alter table public.signatures enable row level security;

revoke all on public.businesses, public.members, public.weeks, public.posts, public.requests, public.signatures from anon, authenticated;
grant select, insert, update, delete on public.businesses, public.members, public.weeks, public.posts to authenticated;
grant select, update, delete on public.requests to authenticated;
-- A sender can fill in only these; status, author and date are set by the database.
grant insert (business_id, kind, details) on public.requests to authenticated;
grant select on public.signatures to authenticated;

create policy "read own or all as owner" on public.businesses for select to authenticated
  using ((select private.is_owner()) or id in (select private.my_businesses()));
create policy "owner adds" on public.businesses for insert to authenticated with check ((select private.is_owner()));
create policy "owner changes" on public.businesses for update to authenticated using ((select private.is_owner())) with check ((select private.is_owner()));
create policy "owner deletes" on public.businesses for delete to authenticated using ((select private.is_owner()));

create policy "read own or all as owner" on public.members for select to authenticated
  using ((select private.is_owner()) or user_id = (select auth.uid()));
create policy "owner adds" on public.members for insert to authenticated with check ((select private.is_owner()));
create policy "owner changes" on public.members for update to authenticated using ((select private.is_owner())) with check ((select private.is_owner()));
create policy "owner deletes" on public.members for delete to authenticated using ((select private.is_owner()));

create policy "read own or all as owner" on public.weeks for select to authenticated
  using ((select private.is_owner()) or business_id in (select private.my_businesses()));
create policy "owner adds" on public.weeks for insert to authenticated with check ((select private.is_owner()));
create policy "owner changes" on public.weeks for update to authenticated using ((select private.is_owner())) with check ((select private.is_owner()));
create policy "owner deletes" on public.weeks for delete to authenticated using ((select private.is_owner()));

create policy "read own or all as owner" on public.posts for select to authenticated
  using ((select private.is_owner()) or business_id in (select private.my_businesses()));
create policy "owner adds" on public.posts for insert to authenticated with check ((select private.is_owner()));
create policy "owner changes" on public.posts for update to authenticated using ((select private.is_owner())) with check ((select private.is_owner()));
create policy "owner deletes" on public.posts for delete to authenticated using ((select private.is_owner()));

create policy "read own or all as owner" on public.requests for select to authenticated
  using ((select private.is_owner()) or business_id in (select private.my_businesses()));
create policy "customer or owner sends" on public.requests for insert to authenticated
  with check ((select private.is_owner()) or business_id in (select private.my_businesses()));
create policy "owner changes" on public.requests for update to authenticated using ((select private.is_owner())) with check ((select private.is_owner()));
create policy "owner deletes" on public.requests for delete to authenticated using ((select private.is_owner()));

create policy "read own or all as owner" on public.signatures for select to authenticated
  using ((select private.is_owner()) or business_id in (select private.my_businesses()));
