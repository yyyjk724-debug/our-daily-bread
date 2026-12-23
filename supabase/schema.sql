-- Run once in a NEW dedicated Supabase project, as the SQL Editor administrator.
-- Re-running is non-destructive; no DROP TABLE, no TRUNCATE, no DELETE.
begin;
create table if not exists public.pair_members (
  user_id uuid primary key references auth.users(id) on delete restrict,
  nickname text not null unique check (length(nickname) between 1 and 50)
);
create or replace function public.is_pair_member()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.pair_members m where m.user_id = (select auth.uid()));
$$;
revoke all on function public.is_pair_member() from public, anon, authenticated;
grant execute on function public.is_pair_member() to authenticated;
alter table public.pair_members enable row level security;
revoke all on public.pair_members from public, anon, authenticated;
grant select on public.pair_members to authenticated;
drop policy if exists pair_members_read on public.pair_members;
create policy pair_members_read on public.pair_members for select to authenticated using ((select public.is_pair_member()));

create table if not exists public.pair_events (
  id uuid primary key,
  kind text not null check (kind in ('comment','mark','mark-delete','scrap','diary','work','archive','overlay','overlay-update','overlay-delete','unlock')),
  payload jsonb not null check (jsonb_typeof(payload) = 'object' and octet_length(payload::text) <= 2000000),
  actor uuid not null default auth.uid() references public.pair_members(user_id) on delete restrict,
  created_at timestamptz not null default now()
);
create index if not exists pair_events_time_idx on public.pair_events(created_at,id);
create index if not exists pair_events_kind_actor_idx on public.pair_events(kind,actor);
alter table public.pair_events enable row level security;
revoke all on public.pair_events from public, anon, authenticated;
grant select on public.pair_events to authenticated;
-- Clients cannot specify another user's actor, a forged server timestamp, or edit existing rows.
grant insert (id,kind,payload) on public.pair_events to authenticated;
drop policy if exists pair_events_read on public.pair_events;
create policy pair_events_read on public.pair_events for select to authenticated using ((select public.is_pair_member()));
drop policy if exists pair_events_append on public.pair_events;
create policy pair_events_append on public.pair_events for insert to authenticated with check ((select public.is_pair_member()) and actor = (select auth.uid()));

-- Letters are stored separately so a recipient cannot read the body from the raw events API.
create table if not exists public.pair_letters (
  id uuid primary key,
  actor uuid not null references public.pair_members(user_id) on delete restrict,
  title text not null check (length(title) between 1 and 300),
  body text not null check (length(body) between 1 and 100000),
  mode text not null check (mode in ('date','last')),
  not_before timestamptz,
  work text,
  created_at timestamptz not null default now(),
  check ((mode='date' and not_before is not null and work is null) or (mode='last' and work is not null and not_before is null))
);
alter table public.pair_letters enable row level security;
revoke all on public.pair_letters from public, anon, authenticated;
-- No ordinary client table policies or grants. Only narrowly scoped functions below.
create or replace function public.create_pair_letter(p_id uuid,p_title text,p_body text,p_mode text,p_not_before timestamptz,p_work text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_pair_member() then raise exception 'Not a pair member' using errcode='42501'; end if;
  insert into public.pair_letters(id,actor,title,body,mode,not_before,work)
  values (p_id,auth.uid(),p_title,p_body,p_mode,p_not_before,p_work)
  on conflict (id) do nothing;
end; $$;
revoke all on function public.create_pair_letter(uuid,text,text,text,timestamptz,text) from public,anon,authenticated;
grant execute on function public.create_pair_letter(uuid,text,text,text,timestamptz,text) to authenticated;
create or replace function public.list_pair_letters()
returns table(id uuid,actor uuid,title text,body text,mode text,not_before timestamptz,work text,created_at timestamptz,unlocked boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_pair_member() then raise exception 'Not a pair member' using errcode='42501'; end if;
  return query
  select l.id,l.actor,l.title,case when g.allowed then l.body else null end,l.mode,l.not_before,l.work,l.created_at,g.allowed
  from public.pair_letters l
  cross join lateral (select (l.actor = auth.uid() or (l.mode='date' and l.not_before <= now()) or (l.mode='last' and exists(select 1 from public.pair_events e where e.actor=auth.uid() and e.kind='unlock' and e.payload->>'work'=l.work))) as allowed) g
  order by l.created_at,l.id;
end; $$;
revoke all on function public.list_pair_letters() from public,anon,authenticated;
grant execute on function public.list_pair_letters() to authenticated;

-- The original novel, its comments, pictures and optional OST never belong in the public GitHub repository.
insert into storage.buckets(id,name,public) values ('pair-private','pair-private',false)
on conflict(id) do update set public=false;
drop policy if exists pair_private_read on storage.objects;
create policy pair_private_read on storage.objects for select to authenticated using (
  bucket_id='pair-private' and (name='source.json' or name like 'ost/%') and (select public.is_pair_member())
);
-- No client storage upload/delete policy. Upload original data via the dashboard as the project administrator.
commit;
