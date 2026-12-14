-- =============================================================================
-- PingMap — Supabase PostgreSQL Schema (Free Tier Ready)
-- Chay file nay trong Supabase Dashboard -> SQL Editor -> Run
-- =============================================================================

create extension if not exists "pgcrypto";

-- 1. Ho so tai khoan (moi tai khoan 1 profile + 1 ma QR rieng co dinh)
create table if not exists public.profiles (
  id uuid primary key default gen_random_uuid(),
  account_code text unique not null,           -- Vi du: PING-849201
  qr_secret text not null,                     -- Ma bao mat co the reset khi can
  display_name text not null default 'Nguoi dung',
  avatar_text text not null default 'PM',
  avatar_color text not null default '#2563eb',
  avatar_url text,
  share_policy text not null default 'always'  -- 'always' | 'while_using'
    check (share_policy in ('always', 'while_using')),
  allow_history_view boolean not null default true,
  bg_enabled boolean not null default true,
  bg_mode text not null default 'smart'        -- 'smart' | 'high' | 'ghost'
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

-- 2. Ket ban 2 chieu qua quet ma QR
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

-- 4. Diem dung do (o dau, gio nao, o bao lau — luu toi da 30 ngay)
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

-- 6. Ham don du lieu cu hon 30 ngay (tu dong chay neu bat pg_cron)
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

-- Neu project Supabase cua ban co bat extension pg_cron, bo comment 2 dong duoi:
-- select cron.schedule('pingmap-30day-cleanup', '0 3 * * *', $$select public.cleanup_older_than_30_days();$$);

-- 7. Bat Realtime cho ban do & chat
alter publication supabase_realtime add table public.profiles;
alter publication supabase_realtime add table public.chat_messages;

-- 8. Row Level Security co ban (cho phep nhom ban be da dang nhap truy cap)
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.location_points enable row level security;
alter table public.stay_points enable row level security;
alter table public.chat_messages enable row level security;

create policy "profiles_read_all_auth" on public.profiles
  for select using (auth.role() = 'authenticated');
create policy "profiles_upsert_own" on public.profiles
  for all using (auth.uid() = id) with check (auth.uid() = id);

create policy "friendships_own" on public.friendships
  for all using (auth.uid() = user_id or auth.uid() = friend_id)
  with check (auth.uid() = user_id or auth.uid() = friend_id);

-- Chi xem duoc lich su cua minh hoac ban be da BAT allow_history_view = true
create policy "loc_read_allowed" on public.location_points
  for select using (
    auth.uid() = user_id
    or exists (
      select 1 from public.profiles p
      join public.friendships f on f.friend_id = p.id and f.user_id = auth.uid()
      where p.id = location_points.user_id and p.allow_history_view = true
    )
  );
create policy "loc_insert_own" on public.location_points
  for insert with check (auth.uid() = user_id);

create policy "stay_read_allowed" on public.stay_points
  for select using (
    auth.uid() = user_id
    or exists (
      select 1 from public.profiles p
      join public.friendships f on f.friend_id = p.id and f.user_id = auth.uid()
      where p.id = stay_points.user_id and p.allow_history_view = true
    )
  );
create policy "stay_write_own" on public.stay_points
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "chat_participants" on public.chat_messages
  for all using (auth.uid() = sender_id or auth.uid() = receiver_id)
  with check (auth.uid() = sender_id);
