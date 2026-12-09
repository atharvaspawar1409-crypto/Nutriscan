-- =====================================================================
-- NutriScan initial database schema
-- Run once in Supabase: Dashboard > SQL Editor > New query > paste > Run.
-- Safe to re-run: every statement checks whether its object already exists.
--
-- Privacy: label PHOTOS are never stored. Only the extracted text and the
-- analysis result are saved, and only when the user taps "Save scan".
-- Every table has Row Level Security so users can only see their own rows.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Helper: keep updated_at current
-- ---------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- profiles: one row per user (id = auth.users.id). No passwords here:
-- passwords live only inside Supabase Auth.
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text check (full_name is null or char_length(full_name) between 1 and 60),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- allergy_profiles: "My Profile", "Mum", ... with their allergens
-- ---------------------------------------------------------------------
create table if not exists public.allergy_profiles (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  profile_name  text not null check (char_length(btrim(profile_name)) between 1 and 40),
  allergens     text[] not null default '{}'
                check (cardinality(allergens) between 1 and 30
                       and array_position(allergens, null) is null),
  notes         text check (notes is null or char_length(notes) <= 300),
  is_active     boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index if not exists allergy_profiles_user_idx on public.allergy_profiles (user_id, created_at);
-- No two profiles of the same user may share a name (case-insensitive).
create unique index if not exists allergy_profiles_user_name_uniq
  on public.allergy_profiles (user_id, lower(btrim(profile_name)));
-- At most one active profile per user.
create unique index if not exists allergy_profiles_one_active
  on public.allergy_profiles (user_id) where is_active;

drop trigger if exists allergy_profiles_updated_at on public.allergy_profiles;
create trigger allergy_profiles_updated_at before update on public.allergy_profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- scan_history: saved scans (text + analysis only, never images)
-- ---------------------------------------------------------------------
create table if not exists public.scan_history (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null default auth.uid() references auth.users (id) on delete cascade,
  allergy_profile_id  uuid references public.allergy_profiles (id) on delete set null,
  profile_name        text check (profile_name is null or char_length(profile_name) <= 40),
  product_name        text check (product_name is null or char_length(product_name) <= 80),
  extracted_text      text not null check (char_length(extracted_text) between 1 and 20000),
  detected_allergens  text[] not null default '{}',
  scan_result         text not null check (scan_result in ('red', 'yellow', 'green')),
  analysis            jsonb not null default '{}'::jsonb,
  ocr_confidence      numeric(5, 2) check (ocr_confidence is null or ocr_confidence between 0 and 100),
  created_at          timestamptz not null default now()
);

create index if not exists scan_history_user_created_idx on public.scan_history (user_id, created_at desc);
create index if not exists scan_history_user_result_idx on public.scan_history (user_id, scan_result);
create index if not exists scan_history_profile_idx on public.scan_history (allergy_profile_id);

-- ---------------------------------------------------------------------
-- notifications: created only by triggers when something real happens
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  type        text not null check (type in ('account', 'profile', 'scan')),
  title       text not null check (char_length(title) <= 120),
  body        text not null default '' check (char_length(body) <= 500),
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);

create index if not exists notifications_user_created_idx on public.notifications (user_id, created_at desc);
create index if not exists notifications_user_unread_idx on public.notifications (user_id) where read_at is null;

-- ---------------------------------------------------------------------
-- products: verified product records for "Safe Alternatives".
-- Clients can only READ. Rows are added by an administrator from a
-- documented source. Empty by default: no invented products.
-- ---------------------------------------------------------------------
create table if not exists public.products (
  id                uuid primary key default gen_random_uuid(),
  name              text not null check (char_length(name) between 1 and 160),
  brand             text,
  category          text,
  image_url         text,
  ingredients_text  text not null check (char_length(ingredients_text) > 0),
  contains_allergens text[] not null default '{}',
  may_contain       text[] not null default '{}',
  source_name       text not null,
  source_url        text,
  last_verified_at  timestamptz not null,
  created_at        timestamptz not null default now()
);

create index if not exists products_category_idx on public.products (lower(category));

-- =====================================================================
-- Row Level Security
-- =====================================================================
alter table public.profiles          enable row level security;
alter table public.allergy_profiles  enable row level security;
alter table public.scan_history      enable row level security;
alter table public.notifications     enable row level security;
alter table public.products          enable row level security;

-- profiles
drop policy if exists "profiles: read own"   on public.profiles;
drop policy if exists "profiles: insert own" on public.profiles;
drop policy if exists "profiles: update own" on public.profiles;
create policy "profiles: read own"   on public.profiles for select to authenticated using ((select auth.uid()) = id);
create policy "profiles: insert own" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "profiles: update own" on public.profiles for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- allergy_profiles
drop policy if exists "allergy_profiles: read own"   on public.allergy_profiles;
drop policy if exists "allergy_profiles: insert own" on public.allergy_profiles;
drop policy if exists "allergy_profiles: update own" on public.allergy_profiles;
drop policy if exists "allergy_profiles: delete own" on public.allergy_profiles;
create policy "allergy_profiles: read own"   on public.allergy_profiles for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "allergy_profiles: insert own" on public.allergy_profiles for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "allergy_profiles: update own" on public.allergy_profiles for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "allergy_profiles: delete own" on public.allergy_profiles for delete to authenticated
  using ((select auth.uid()) = user_id);

-- scan_history (no update policy: saved scans are a record and are not edited)
drop policy if exists "scan_history: read own"   on public.scan_history;
drop policy if exists "scan_history: insert own" on public.scan_history;
drop policy if exists "scan_history: delete own" on public.scan_history;
create policy "scan_history: read own"   on public.scan_history for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "scan_history: insert own" on public.scan_history for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and (allergy_profile_id is null or exists (
      select 1 from public.allergy_profiles p
      where p.id = allergy_profile_id and p.user_id = (select auth.uid())
    ))
  );
create policy "scan_history: delete own" on public.scan_history for delete to authenticated
  using ((select auth.uid()) = user_id);

-- notifications (users can read, mark read, delete; only triggers insert)
drop policy if exists "notifications: read own"   on public.notifications;
drop policy if exists "notifications: update own" on public.notifications;
drop policy if exists "notifications: delete own" on public.notifications;
create policy "notifications: read own"   on public.notifications for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "notifications: update own" on public.notifications for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "notifications: delete own" on public.notifications for delete to authenticated
  using ((select auth.uid()) = user_id);

-- products: read-only for signed-in users
drop policy if exists "products: read" on public.products;
create policy "products: read" on public.products for select to authenticated using (true);

-- Users may only change these notification columns.
revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;
revoke insert, update, delete on public.products from anon, authenticated;

-- =====================================================================
-- Triggers and functions
-- =====================================================================

-- New user: create profile row + welcome notification.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, nullif(left(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), 60), ''))
  on conflict (id) do nothing;

  insert into public.notifications (user_id, type, title, body)
  values (new.id, 'account', 'Welcome to NutriScan',
          'Your account is ready. Create an allergy profile to start scanning labels.');
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Profile created / updated / deleted -> notification.
create or replace function public.notify_allergy_profile_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, type, title, body)
    values (new.user_id, 'profile', 'Profile created', format('"%s" was added to your allergy profiles.', new.profile_name));
  elsif tg_op = 'UPDATE' then
    -- Only real content changes, not switching the active profile.
    if new.profile_name is distinct from old.profile_name
       or new.allergens is distinct from old.allergens
       or new.notes is distinct from old.notes then
      insert into public.notifications (user_id, type, title, body)
      values (new.user_id, 'profile', 'Profile updated', format('"%s" was updated.', new.profile_name));
    end if;
  elsif tg_op = 'DELETE' then
    -- Skip when the whole account is being deleted.
    if exists (select 1 from auth.users u where u.id = old.user_id) then
      insert into public.notifications (user_id, type, title, body)
      values (old.user_id, 'profile', 'Profile deleted', format('"%s" was removed.', old.profile_name));
    end if;
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists allergy_profiles_notify on public.allergy_profiles;
create trigger allergy_profiles_notify after insert or update or delete on public.allergy_profiles
  for each row execute function public.notify_allergy_profile_change();

-- Scan saved -> notification.
create or replace function public.notify_scan_saved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.notifications (user_id, type, title, body)
  values (
    new.user_id, 'scan', 'Scan saved',
    format('%s was saved with result: %s.',
           coalesce(nullif(new.product_name, ''), 'Your scan'),
           case new.scan_result
             when 'red' then 'potential allergen detected'
             when 'yellow' then 'manual verification required'
             else 'no selected allergen detected'
           end)
  );
  return new;
end;
$$;

drop trigger if exists scan_history_notify on public.scan_history;
create trigger scan_history_notify after insert on public.scan_history
  for each row execute function public.notify_scan_saved();

-- Make one profile active (and all others inactive) in a single step.
create or replace function public.set_active_allergy_profile(profile_id uuid)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if not exists (select 1 from public.allergy_profiles where id = profile_id and user_id = uid) then
    raise exception 'Profile not found' using errcode = 'P0002';
  end if;
  update public.allergy_profiles set is_active = false where user_id = uid and is_active and id <> profile_id;
  update public.allergy_profiles set is_active = true  where id = profile_id and user_id = uid;
end;
$$;

-- Permanently delete the calling user's account and ALL their data
-- (cascades to profiles, allergy_profiles, scan_history, notifications).
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
revoke all on function public.set_active_allergy_profile(uuid) from public, anon;
grant execute on function public.set_active_allergy_profile(uuid) to authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.notify_allergy_profile_change() from public, anon, authenticated;
revoke all on function public.notify_scan_saved() from public, anon, authenticated;
