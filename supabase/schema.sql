-- =============================================================================
-- PingMap — Supabase PostgreSQL Schema v2 (2-Way QR Pairing + Zero Auth Friction)
-- Huong dan: Supabase Dashboard -> SQL Editor -> New query -> Dan toan bo -> Run
-- =============================================================================

create extension if not exists "pgcrypto";

-- 1. Ho so tai khoan (moi thiet bi 1 UUID + 1 ma QR rieng co dinh)
create table if not exists public.profiles (
  id uuid primary key,
  account_code text unique not null,
  qr_secret text not null,
  display_name text not null default 'Tai khoan cua toi',
  avatar_text text not null default 'PM',
  avatar_color text not null default '#2563eb',
  avatar_url text,
  share_policy text not null default 'always'
    check (share_policy in ('always', 'while_using')),
  allow_history_view boolean not null default true,
  bg_enabled boolean not null default true,
  bg_mode text not null default 'smart'
    check (bg_mode in ('smart', 'high', 'ghost')),
  last_lat double precision,
  last_lng double precision,
  last_speed_kmh double precision default 0,
  last_place_name text,
  last_battery int default 100,
  is_moving boolean default false,
  stay_since timestamptz,
  updated_at timestamptz not null default now()
);

-- 2. Ket ban 2 chieu qua quet ma QR (A <-> B)
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  friend_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, friend_id)
);

-- 3. Lich su toa do (chi luu toi da 30 ngay)
create table if not exists public.location_points (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  speed_kmh double precision not null default 0,
  accuracy_m double precision,
  recorded_at timestamptz not null default now()
);

create index if not exists idx_loc_user_time
  on public.location_points (user_id, recorded_at desc);

-- 4. Diem dung do (o dau, gio nao, o bao lau — toi da 30 ngay)
create table if not exists public.stay_points (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  place_name text not null,
  lat double precision not null,
  lng double precision not null,
  arrived_at timestamptz not null,
  departed_at timestamptz,
  duration_seconds int not null default 0
);

create index if not exists idx_stay_user_time
  on public.stay_points (user_id, arrived_at desc);

-- 5. Tin nhan Chat truc tiep (ho tro gui ghim vi tri)
create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  pin_name text,
  pin_lat double precision,
  pin_lng double precision,
  created_at timestamptz not null default now()
);

create index if not exists idx_chat_pair_time
  on public.chat_messages (sender_id, receiver_id, created_at desc);

-- 6. Ham RPC ghep doi ban be 2 CHIEU tu dong khi quet ma QR
-- Khi B quet ma QR cua A -> he thong tu dong chen ca (B -> A) va (A -> B)
create or replace function public.pair_friends_by_qr(
  p_scanner_id uuid,
  p_target_code text,
  p_target_secret text default ''
)
returns setof public.profiles
language plpgsql
security definer
as $$
declare
  v_target_id uuid;
begin
  select id into v_target_id
    from public.profiles
   where upper(account_code) = upper(trim(p_target_code))
     and (coalesce(trim(p_target_secret), '') = '' or qr_secret = trim(p_target_secret))
   limit 1;

  if v_target_id is null then
    raise exception 'Khong tim thay tai khoan % hoac ma bao mat QR da doi.', p_target_code;
  end if;

  if v_target_id = p_scanner_id then
    raise exception 'Khong the tu quet ma QR cua chinh minh.';
  end if;

  -- Chen 2 chieu dong thoi: B co A va A cung tu dong co B
  insert into public.friendships (user_id, friend_id)
  values (p_scanner_id, v_target_id), (v_target_id, p_scanner_id)
  on conflict (user_id, friend_id) do nothing;

  return query select * from public.profiles where id = v_target_id;
end;
$$;

-- 7. Ham don du lieu cu hon 30 ngay
create or replace function public.cleanup_older_than_30_days()
returns void
language plpgsql
security definer
as $$
begin
  delete from public.location_points
   where recorded_at < now() - interval '30 days';
  delete from public.stay_points
   where arrived_at < now() - interval '30 days';
end;
$$;

-- 8. Bat Realtime (an toan neu chay lai nhieu lan)
do $$
begin
  begin
    alter publication supabase_realtime add table public.profiles;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.friendships;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.chat_messages;
  exception when duplicate_object then null;
  end;
end $$;

-- 9. Cap quyen cho role anon/authenticated (phu hop project Supabase ca nhan dung rieng)
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.location_points enable row level security;
alter table public.stay_points enable row level security;
alter table public.chat_messages enable row level security;

drop policy if exists "profiles_read_all_auth" on public.profiles;
drop policy if exists "profiles_upsert_own" on public.profiles;
drop policy if exists "profiles_open_personal" on public.profiles;
create policy "profiles_open_personal" on public.profiles
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "friendships_own" on public.friendships;
drop policy if exists "friendships_open_personal" on public.friendships;
create policy "friendships_open_personal" on public.friendships
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "loc_read_allowed" on public.location_points;
drop policy if exists "loc_insert_own" on public.location_points;
drop policy if exists "loc_open_personal" on public.location_points;
create policy "loc_open_personal" on public.location_points
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "stay_read_allowed" on public.stay_points;
drop policy if exists "stay_write_own" on public.stay_points;
drop policy if exists "stay_open_personal" on public.stay_points;
create policy "stay_open_personal" on public.stay_points
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "chat_participants" on public.chat_messages;
drop policy if exists "chat_open_personal" on public.chat_messages;
create policy "chat_open_personal" on public.chat_messages
  for all to anon, authenticated using (true) with check (true);

grant execute on function public.pair_friends_by_qr(uuid, text, text) to anon, authenticated;
