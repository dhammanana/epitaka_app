-- ============================================================================
-- 0002_chat.sql — community chat of the website (epitaka.org/chat) and the app
--
-- Run it in the Supabase SQL editor (Dashboard → SQL → New query). It can be
-- run again safely. Afterwards:
--
--   1. Authentication → URL Configuration → Redirect URLs: add
--        https://epitaka.org/**
--   2. Sign in once in the app or on the website, then make yourself admin:
--        select chat_make_admin('your-google-address@example.org');
--   3. Optional, Telegram alerts for messages and reports: choose a long random
--      secret, put it in the website's .env as CHAT_HOOK_SECRET, and run
--        insert into chat_private.config values
--          ('hook_url', 'https://epitaka.org/api/hooks/chat'),
--          ('hook_secret', 'THE SECRET')
--        on conflict (key) do update set value = excluded.value;
--
-- Clients can only READ the tables. Everything that writes is a function below,
-- so the limits against spam hold for every client, also for a script that
-- talks to the API directly.
-- ============================================================================

create extension if not exists pg_net;

-- ── Tables ──────────────────────────────────────────────────────────────────

create table if not exists chat_profiles (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 60),
  avatar_url   text not null default '',
  role         text not null default 'member' check (role in ('member', 'moderator', 'admin')),
  created_at   timestamptz not null default now()
);

create table if not exists chat_groups (
  id          bigint generated always as identity primary key,
  slug        text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{0,39}$'),
  name        text not null check (char_length(name) between 1 and 60),
  description text not null default '' check (char_length(description) <= 300),
  icon        text not null default '💬' check (char_length(icon) <= 8),
  lang        text,                             -- the translation it is about
  position    integer not null default 100,
  read_only   boolean not null default false,   -- only moderators may write
  archived    boolean not null default false,
  created_at  timestamptz not null default now()
);

create table if not exists chat_messages (
  id         bigint generated always as identity primary key,
  group_id   bigint not null references chat_groups (id) on delete cascade,
  user_id    uuid not null references chat_profiles (user_id) on delete cascade,
  body       text not null check (char_length(body) <= 2000),
  reply_to   bigint references chat_messages (id) on delete set null,
  passage    jsonb,                             -- {lang, book_id, para_id, line_id, quote}
  status     text not null default 'visible' check (status in ('visible', 'hidden', 'deleted')),
  created_at timestamptz not null default now(),
  edited_at  timestamptz
);
create index if not exists chat_messages_group_idx on chat_messages (group_id, id desc);
create index if not exists chat_messages_user_idx on chat_messages (user_id, created_at desc);

create table if not exists chat_blocks (
  user_id    uuid not null references chat_profiles (user_id) on delete cascade,
  blocked_id uuid not null references chat_profiles (user_id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, blocked_id)
);

create table if not exists chat_reads (
  user_id  uuid not null references chat_profiles (user_id) on delete cascade,
  group_id bigint not null references chat_groups (id) on delete cascade,
  last_id  bigint not null default 0,
  primary key (user_id, group_id)
);

-- Not reachable through the API: bans, reports and the text of messages that
-- were taken down (the message row itself is emptied, so that every open
-- screen drops the text at once).
create schema if not exists chat_private;
revoke all on schema chat_private from public, anon, authenticated;

create table if not exists chat_private.config (key text primary key, value text not null);
create table if not exists chat_private.bans (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  until      timestamptz not null,
  created_at timestamptz not null default now()
);
create table if not exists chat_private.reports (
  message_id  bigint not null references public.chat_messages (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  reason      text not null default '',
  created_at  timestamptz not null default now(),
  resolved_at timestamptz,
  primary key (message_id, user_id)
);
create table if not exists chat_private.removed (
  message_id bigint primary key references public.chat_messages (id) on delete cascade,
  body       text not null,
  passage    jsonb
);

-- ── Reading ─────────────────────────────────────────────────────────────────

alter table chat_profiles enable row level security;
alter table chat_groups   enable row level security;
alter table chat_messages enable row level security;
alter table chat_blocks   enable row level security;
alter table chat_reads    enable row level security;

revoke all on chat_profiles, chat_groups, chat_messages, chat_blocks, chat_reads
  from anon, authenticated;
grant select on chat_profiles, chat_groups, chat_messages to anon, authenticated;
grant select on chat_blocks, chat_reads to authenticated;

drop policy if exists "chat_profiles_read" on chat_profiles;
create policy "chat_profiles_read" on chat_profiles for select using (true);
drop policy if exists "chat_groups_read" on chat_groups;
create policy "chat_groups_read" on chat_groups for select using (true);
drop policy if exists "chat_messages_read" on chat_messages;
create policy "chat_messages_read" on chat_messages for select using (true);
drop policy if exists "chat_blocks_own" on chat_blocks;
create policy "chat_blocks_own" on chat_blocks for select using (auth.uid() = user_id);
drop policy if exists "chat_reads_own" on chat_reads;
create policy "chat_reads_own" on chat_reads for select using (auth.uid() = user_id);

-- ── Helpers ─────────────────────────────────────────────────────────────────

create or replace function chat_private.role_of(uid uuid) returns text
language sql stable security definer set search_path = '' as $$
  select role from public.chat_profiles where user_id = uid
$$;

create or replace function chat_private.need_staff() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(chat_private.role_of(auth.uid()), '') not in ('admin', 'moderator') then
    raise exception 'Only a moderator can do this' using errcode = 'P0001';
  end if;
end $$;

create or replace function chat_private.need_admin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(chat_private.role_of(auth.uid()), '') <> 'admin' then
    raise exception 'Only an admin can do this' using errcode = 'P0001';
  end if;
end $$;

create or replace function chat_private.notify(event text, mid bigint, content text, why text)
returns void language plpgsql security definer set search_path = '' as $$
declare url text; secret text; g public.chat_groups; who text;
begin
  select value into url from chat_private.config where key = 'hook_url';
  select value into secret from chat_private.config where key = 'hook_secret';
  if url is null or secret is null then return; end if;
  select gr.* into g from public.chat_groups gr
    join public.chat_messages m on m.group_id = gr.id where m.id = mid;
  select p.display_name into who from public.chat_profiles p
    join public.chat_messages m on m.user_id = p.user_id where m.id = mid;
  perform net.http_post(
    url := url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'X-Hook-Secret', secret),
    body := jsonb_build_object('event', event, 'group', g.name, 'slug', g.slug,
                               'sender', who, 'text', content, 'reason', why));
exception when others then
  return;  -- an alert must never stop a message
end $$;

create or replace function chat_private.take_down(mid bigint, new_status text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into chat_private.removed (message_id, body, passage)
    select id, body, passage from public.chat_messages where id = mid and status = 'visible'
    on conflict do nothing;
  update public.chat_messages set status = new_status, body = '', passage = null where id = mid;
end $$;

-- ── Members ─────────────────────────────────────────────────────────────────

-- Called after sign-in. Only accounts that came from Google or Apple may take
-- part: an address typed into the public sign-up API is not enough.
create or replace function chat_join() returns chat_profiles
language plpgsql security definer set search_path = '' as $$
declare u auth.users; p public.chat_profiles;
begin
  select * into u from auth.users where id = auth.uid();
  if u.id is null or not coalesce(u.raw_app_meta_data -> 'providers', '[]') ?| array['google', 'apple'] then
    raise exception 'Please sign in with Google' using errcode = 'P0001';
  end if;
  insert into public.chat_profiles (user_id, display_name, avatar_url) values (
    u.id,
    left(coalesce(nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
                  nullif(trim(u.raw_user_meta_data ->> 'name'), ''), 'Reader'), 60),
    case when u.raw_user_meta_data ->> 'avatar_url' like 'https://%.googleusercontent.com/%'
         then left(u.raw_user_meta_data ->> 'avatar_url', 500) else '' end)
  on conflict (user_id) do nothing;
  select * into p from public.chat_profiles where user_id = u.id;
  return p;
end $$;

create or replace function chat_rename(new_name text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if char_length(trim(coalesce(new_name, ''))) not between 1 and 60 then
    raise exception 'The name must have 1 to 60 characters' using errcode = 'P0001';
  end if;
  update public.chat_profiles set display_name = trim(new_name) where user_id = auth.uid();
end $$;

-- ── Messages ────────────────────────────────────────────────────────────────

create or replace function chat_send(
  p_group bigint, p_body text, p_reply_to bigint default null, p_passage jsonb default null
) returns chat_messages
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my_role text;
  g public.chat_groups;
  msg public.chat_messages;
  content text := trim(coalesce(p_body, ''));
  minute_count int; hour_count int; day_count int;
begin
  -- One message at a time per person, so parallel requests cannot pass the limits.
  perform pg_advisory_xact_lock(hashtextextended(me::text, 42));
  my_role := chat_private.role_of(me);
  if my_role is null then
    raise exception 'Please sign in first' using errcode = 'P0001';
  end if;
  if exists (select 1 from chat_private.bans where user_id = me and until > now()) then
    raise exception 'You cannot write in the chat at the moment' using errcode = 'P0001';
  end if;
  select * into g from public.chat_groups where id = p_group and not archived;
  if g.id is null then
    raise exception 'This group is closed' using errcode = 'P0001';
  end if;
  if g.read_only and my_role = 'member' then
    raise exception 'Only moderators can write in this group' using errcode = 'P0001';
  end if;
  if char_length(content) not between 1 and 2000 then
    raise exception 'A message can have up to 2000 characters' using errcode = 'P0001';
  end if;

  if my_role = 'member' then
    select count(*) filter (where created_at > now() - interval '1 minute'),
           count(*) filter (where created_at > now() - interval '1 hour'),
           count(*)
      into minute_count, hour_count, day_count
      from public.chat_messages where user_id = me and created_at > now() - interval '1 day';
    if minute_count >= 5 or hour_count >= 60 or day_count >= 300 then
      raise exception 'Too many messages. Please wait a little.' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.chat_messages where user_id = me and body = content
               and created_at > now() - interval '10 minutes') then
      raise exception 'You have just sent this message' using errcode = 'P0001';
    end if;
  end if;

  if p_reply_to is not null and not exists (
      select 1 from public.chat_messages where id = p_reply_to and group_id = p_group) then
    p_reply_to := null;
  end if;
  if p_passage is not null then
    p_passage := jsonb_build_object(
      'lang',    left(p_passage ->> 'lang', 10),
      'book_id', left(p_passage ->> 'book_id', 64),
      'para_id', (p_passage ->> 'para_id')::int,
      'line_id', (p_passage ->> 'line_id')::int,
      'quote',   left(p_passage ->> 'quote', 400));
  end if;

  insert into public.chat_messages (group_id, user_id, body, reply_to, passage)
    values (p_group, me, content, p_reply_to, p_passage) returning * into msg;
  perform chat_private.notify('message', msg.id, content, '');
  return msg;
end $$;

create or replace function chat_edit(p_message bigint, p_body text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if char_length(trim(coalesce(p_body, ''))) not between 1 and 2000 then
    raise exception 'A message can have up to 2000 characters' using errcode = 'P0001';
  end if;
  if exists (select 1 from chat_private.bans where user_id = auth.uid() and until > now()) then
    raise exception 'You cannot write in the chat at the moment' using errcode = 'P0001';
  end if;
  update public.chat_messages set body = trim(p_body), edited_at = now()
    where id = p_message and user_id = auth.uid() and status = 'visible'
      and created_at > now() - interval '1 day';
  if not found then
    raise exception 'This message can no longer be edited' using errcode = 'P0001';
  end if;
end $$;

-- The writer or a moderator.
create or replace function chat_delete(p_message bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.chat_messages where id = p_message and user_id = auth.uid()) then
    perform chat_private.need_staff();
  end if;
  perform chat_private.take_down(p_message, 'deleted');
  update chat_private.reports set resolved_at = now()
    where message_id = p_message and resolved_at is null;
end $$;

create or replace function chat_mark_read(p_group bigint, p_last bigint) returns void
language sql security definer set search_path = '' as $$
  insert into public.chat_reads (user_id, group_id, last_id)
    select user_id, p_group, p_last from public.chat_profiles where user_id = auth.uid()
  on conflict (user_id, group_id)
    do update set last_id = greatest(public.chat_reads.last_id, excluded.last_id)
$$;

-- Unread messages per group, for the list of groups.
create or replace function chat_unread() returns table (group_id bigint, unread bigint)
language sql stable security definer set search_path = '' as $$
  select g.id, (select count(*) from (
      select 1 from public.chat_messages m
      where m.group_id = g.id and m.id > coalesce(r.last_id, 0)
        and m.user_id <> auth.uid() and m.status = 'visible' limit 100) s)
  from public.chat_groups g
  left join public.chat_reads r on r.group_id = g.id and r.user_id = auth.uid()
  where not g.archived and auth.uid() is not null
$$;

-- ── Reports, blocks and moderation ──────────────────────────────────────────

create or replace function chat_report(p_message bigint, p_reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare content text; open_reports int;
begin
  if chat_private.role_of(auth.uid()) is null then
    raise exception 'Please sign in first' using errcode = 'P0001';
  end if;
  if (select count(*) from chat_private.reports
      where user_id = auth.uid() and created_at > now() - interval '1 day') >= 20 then
    raise exception 'Too many reports today' using errcode = 'P0001';
  end if;
  select body into content from public.chat_messages where id = p_message and status = 'visible';
  if content is null then return; end if;
  insert into chat_private.reports (message_id, user_id, reason)
    values (p_message, auth.uid(), left(coalesce(p_reason, ''), 300)) on conflict do nothing;
  if not found then return; end if;
  perform chat_private.notify('report', p_message, content, left(coalesce(p_reason, ''), 300));
  -- Three people are enough to take a message down until a moderator looks,
  -- unless a moderator has already kept it or it is a moderator's own.
  select count(*) into open_reports from chat_private.reports
    where message_id = p_message and resolved_at is null;
  if open_reports >= 3
     and not exists (select 1 from chat_private.reports
                     where message_id = p_message and resolved_at is not null)
     and (select chat_private.role_of(user_id) from public.chat_messages where id = p_message) = 'member'
  then
    perform chat_private.take_down(p_message, 'hidden');
  end if;
end $$;

create or replace function chat_block(p_user uuid, p_blocked boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_blocked then
    if p_user = auth.uid() then return; end if;
    insert into public.chat_blocks (user_id, blocked_id) values (auth.uid(), p_user)
      on conflict do nothing;
  else
    delete from public.chat_blocks where user_id = auth.uid() and blocked_id = p_user;
  end if;
end $$;

create or replace function chat_open_reports() returns table (
  message_id bigint, group_id bigint, user_id uuid, sender text, body text,
  hidden boolean, reports bigint, reasons text, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform chat_private.need_staff();
  return query
    select m.id, m.group_id, m.user_id, p.display_name, coalesce(d.body, m.body),
           m.status = 'hidden', count(*), string_agg(nullif(r.reason, ''), ' · '), m.created_at
    from chat_private.reports r
    join public.chat_messages m on m.id = r.message_id
    join public.chat_profiles p on p.user_id = m.user_id
    left join chat_private.removed d on d.message_id = m.id
    where r.resolved_at is null
    group by m.id, p.display_name, d.body order by max(r.created_at) desc limit 100;
end $$;

-- Keep a reported message (and show it again if it was hidden).
create or replace function chat_keep(p_message bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform chat_private.need_staff();
  update public.chat_messages m set status = 'visible', body = d.body, passage = d.passage
    from chat_private.removed d where d.message_id = m.id and m.id = p_message and m.status = 'hidden';
  delete from chat_private.removed d using public.chat_messages m
    where d.message_id = m.id and m.id = p_message and m.status = 'visible';
  update chat_private.reports set resolved_at = now()
    where message_id = p_message and resolved_at is null;
end $$;

-- p_days = 0 lifts the ban. p_clean also removes what they wrote in the last day.
create or replace function chat_ban(p_user uuid, p_days int, p_clean boolean default false) returns void
language plpgsql security definer set search_path = '' as $$
declare m bigint;
begin
  perform chat_private.need_staff();
  if chat_private.role_of(p_user) <> 'member' then
    raise exception 'A moderator cannot be banned' using errcode = 'P0001';
  end if;
  if p_days <= 0 then
    delete from chat_private.bans where user_id = p_user;
    return;
  end if;
  insert into chat_private.bans (user_id, until)
    values (p_user, now() + make_interval(days => least(p_days, 36500)))
    on conflict (user_id) do update set until = excluded.until;
  if p_clean then
    for m in select id from public.chat_messages where user_id = p_user
        and status = 'visible' and created_at > now() - interval '1 day' loop
      perform chat_private.take_down(m, 'deleted');
    end loop;
  end if;
end $$;

create or replace function chat_bans() returns table (user_id uuid, name text, until timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform chat_private.need_staff();
  return query select b.user_id, p.display_name, b.until from chat_private.bans b
    join public.chat_profiles p on p.user_id = b.user_id where b.until > now() order by b.created_at desc;
end $$;

create or replace function chat_set_role(p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform chat_private.need_admin();
  if p_role not in ('member', 'moderator') or chat_private.role_of(p_user) = 'admin' then
    raise exception 'This role cannot be changed here' using errcode = 'P0001';
  end if;
  update public.chat_profiles set role = p_role where user_id = p_user;
end $$;

-- ── Groups (admin) ──────────────────────────────────────────────────────────

-- p_id null creates a group. Its slug is its address and never changes.
create or replace function chat_save_group(
  p_id bigint, p_slug text, p_name text, p_description text default '', p_icon text default '💬',
  p_lang text default null, p_read_only boolean default false, p_archived boolean default false
) returns chat_groups
language plpgsql security definer set search_path = '' as $$
declare g public.chat_groups;
begin
  perform chat_private.need_admin();
  if p_id is null then
    insert into public.chat_groups (slug, name, description, icon, lang, read_only, position)
      values (p_slug, trim(p_name), trim(p_description), coalesce(nullif(p_icon, ''), '💬'),
              nullif(p_lang, ''), p_read_only,
              (select coalesce(max(position), 0) + 10 from public.chat_groups))
      returning * into g;
  else
    update public.chat_groups set name = trim(p_name), description = trim(p_description),
        icon = coalesce(nullif(p_icon, ''), '💬'), lang = nullif(p_lang, ''),
        read_only = p_read_only, archived = p_archived
      where id = p_id returning * into g;
  end if;
  return g;
exception
  when unique_violation then
    raise exception 'A group with this address already exists' using errcode = 'P0001';
  when check_violation then
    raise exception 'Please check the name and the address of the group' using errcode = 'P0001';
end $$;

create or replace function chat_order_groups(p_ids bigint[]) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform chat_private.need_admin();
  update public.chat_groups g set position = o.n * 10
    from unnest(p_ids) with ordinality as o (id, n) where g.id = o.id;
end $$;

-- ── Account ─────────────────────────────────────────────────────────────────

-- Required by the app stores. Removes the account with its highlights, notes,
-- bookmarks and messages (everything hangs on auth.users).
create or replace function delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Please sign in first' using errcode = 'P0001';
  end if;
  delete from auth.users where id = auth.uid();
end $$;

-- For the SQL editor only (no client may call it).
create or replace function chat_make_admin(p_email text) returns text
language plpgsql security definer set search_path = '' as $$
declare u auth.users;
begin
  select * into u from auth.users where lower(email) = lower(p_email)
    and coalesce(raw_app_meta_data -> 'providers', '[]') ? 'google';
  if u.id is null then return 'No Google account with this address has signed in yet'; end if;
  insert into public.chat_profiles (user_id, display_name, role)
    values (u.id, left(coalesce(nullif(u.raw_user_meta_data ->> 'full_name', ''), 'Admin'), 60), 'admin')
    on conflict (user_id) do update set role = 'admin';
  return 'Done';
end $$;

-- ── Who may call what ───────────────────────────────────────────────────────
-- Supabase lets anon and authenticated call every new function by default.

revoke execute on all functions in schema chat_private from public, anon, authenticated;
revoke execute on function chat_make_admin(text) from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'chat_join()', 'chat_rename(text)', 'chat_send(bigint, text, bigint, jsonb)',
    'chat_edit(bigint, text)', 'chat_delete(bigint)', 'chat_mark_read(bigint, bigint)',
    'chat_unread()', 'chat_report(bigint, text)', 'chat_block(uuid, boolean)',
    'chat_open_reports()', 'chat_keep(bigint)', 'chat_ban(uuid, int, boolean)', 'chat_bans()',
    'chat_set_role(uuid, text)', 'chat_order_groups(bigint[])', 'delete_my_account()',
    'chat_save_group(bigint, text, text, text, text, text, boolean, boolean)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ── Realtime ────────────────────────────────────────────────────────────────

do $$
declare t text;
begin
  foreach t in array array['chat_messages', 'chat_groups'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ── First groups (the admin can rename, order and close them) ───────────────

insert into chat_groups (slug, name, description, icon, lang, position) values
  ('suggestions',   'Suggestions',      'Ideas for the website and the app', '💡', null, 10),
  ('pali-speaking', 'Pāli speaking',    'Practise speaking and writing Pāli', '🗣️', null, 20),
  ('meditation',    'Meditation notes', 'Notes and questions about practice', '🪷', null, 30),
  ('en', 'English translation',    'How to translate well into English',    '📖', 'en', 40),
  ('my', 'Myanmar translation',    'How to translate well into Myanmar',    '📖', 'my', 50),
  ('si', 'Sinhala translation',    'How to translate well into Sinhala',    '📖', 'si', 60),
  ('th', 'Thai translation',       'How to translate well into Thai',       '📖', 'th', 70),
  ('vi', 'Vietnamese translation', 'How to translate well into Vietnamese', '📖', 'vi', 80)
on conflict (slug) do nothing;
