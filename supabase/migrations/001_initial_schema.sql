-- =============================================================================
-- Sensory-Pin: Local-First Supabase PostgreSQL Schema (#16)
-- =============================================================================
-- IMPORTANT (`AGENTS.md` Section 3):
--   Do NOT apply this migration to cloud Supabase without explicit owner
--   approval after local testing passes.
-- =============================================================================

create extension if not exists pgcrypto;

-- 1. Caretakers (1-to-1 with Supabase Auth users)
create table if not exists public.caretakers (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  full_name text not null default '',
  unlock_pin_hash text not null default '',
  created_at timestamptz not null default now()
);

-- 2. Assigned Wearer Profiles (supports Caretaker Gmail + optional paired wearer email)
create table if not exists public.assigned_users (
  id uuid primary key default gen_random_uuid(),
  caretaker_id uuid not null references public.caretakers(id) on delete cascade,
  user_email text,
  user_name text not null default '',
  disability_type text not null default 'blind_low_vision'
    check (disability_type in ('blind_low_vision', 'deaf_blind', 'hard_of_hearing_deaf')),
  active_profile text not null default 'navigation'
    check (active_profile in ('navigation', 'deaf_blind')),
  alert_preset text not null default 'balanced'
    check (alert_preset in ('close', 'balanced', 'wide')),
  danger_threshold_cm double precision not null default 50.0,
  caution_threshold_cm double precision not null default 100.0,
  haptics_enabled boolean not null default true,
  vibration_strength double precision not null default 1.0,
  visual_alerts_enabled boolean not null default true,
  tts_enabled boolean not null default true,
  tts_speech_rate double precision not null default 0.50,
  location_sharing_enabled boolean not null default true,
  caregiver_phone text not null default '',
  pair_id text,
  updated_at timestamptz not null default now()
);

create index if not exists idx_assigned_users_caretaker_id
  on public.assigned_users(caretaker_id);

create index if not exists idx_assigned_users_user_email
  on public.assigned_users(lower(user_email));

-- 3. Live Device Telemetry (last-known status + optional GPS coordinates)
create table if not exists public.device_telemetry (
  user_id uuid primary key references public.assigned_users(id) on delete cascade,
  is_pin_connected boolean not null default false,
  input_source text not null default 'simulator'
    check (input_source in ('esp32_usb', 'phone_camera', 'simulator')),
  latest_distance_mm integer not null default 0,
  alert_level text not null default 'unknown'
    check (alert_level in ('safe', 'caution', 'danger', 'unknown')),
  last_latitude double precision,
  last_longitude double precision,
  last_seen_at timestamptz not null default now()
);

-- 4. Emergency SOS Event Log
create table if not exists public.sos_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.assigned_users(id) on delete cascade,
  trigger_source text not null default 'app_button'
    check (trigger_source in ('hardware_switch', 'app_button')),
  latitude double precision,
  longitude double precision,
  status text not null default 'active'
    check (status in ('active', 'acknowledged', 'resolved')),
  created_at timestamptz not null default now()
);

create index if not exists idx_sos_events_user_created
  on public.sos_events(user_id, created_at desc);

-- =============================================================================
-- Row Level Security (RLS) — Least-Privilege Owner Isolation
-- =============================================================================
alter table public.caretakers enable row level security;
alter table public.assigned_users enable row level security;
alter table public.device_telemetry enable row level security;
alter table public.sos_events enable row level security;

-- caretakers policies
create policy "caretakers_select_own"
  on public.caretakers for select
  using ((select auth.uid()) = id);

create policy "caretakers_insert_own"
  on public.caretakers for insert
  with check ((select auth.uid()) = id);

create policy "caretakers_update_own"
  on public.caretakers for update
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- assigned_users policies
create policy "assigned_users_select_own"
  on public.assigned_users for select
  using ((select auth.uid()) = caretaker_id);

create policy "assigned_users_insert_own"
  on public.assigned_users for insert
  with check ((select auth.uid()) = caretaker_id);

create policy "assigned_users_update_own"
  on public.assigned_users for update
  using ((select auth.uid()) = caretaker_id)
  with check ((select auth.uid()) = caretaker_id);

create policy "assigned_users_delete_own"
  on public.assigned_users for delete
  using ((select auth.uid()) = caretaker_id);

-- device_telemetry policies
create policy "device_telemetry_all_own"
  on public.device_telemetry for all
  using (
    exists (
      select 1 from public.assigned_users u
      where u.id = device_telemetry.user_id
        and u.caretaker_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.assigned_users u
      where u.id = device_telemetry.user_id
        and u.caretaker_id = (select auth.uid())
    )
  );

-- sos_events policies
create policy "sos_events_all_own"
  on public.sos_events for all
  using (
    exists (
      select 1 from public.assigned_users u
      where u.id = sos_events.user_id
        and u.caretaker_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.assigned_users u
      where u.id = sos_events.user_id
        and u.caretaker_id = (select auth.uid())
    )
  );

-- =============================================================================
-- Realtime Publication (Uncomment when explicitly promoted to cloud Supabase)
-- =============================================================================
-- alter publication supabase_realtime add table public.assigned_users;
-- alter publication supabase_realtime add table public.device_telemetry;
-- alter publication supabase_realtime add table public.sos_events;
