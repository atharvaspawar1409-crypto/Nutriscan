-- =====================================================================
-- NutriScan database tests
-- Run in Supabase: Dashboard > SQL Editor > New query > paste > Run.
--
-- Everything runs inside ONE transaction that is ROLLED BACK at the end,
-- so the two test users and their data are never saved.
-- If a check fails, the editor stops and shows "FAILED: ..." with the reason.
-- If every check passes, the last result says "ALL DATABASE TESTS PASSED".
-- =====================================================================

begin;

-- Two throw-away users (created as the database owner, like Supabase Auth does).
insert into auth.users (id, email, aud, role, raw_user_meta_data)
values
  ('00000000-0000-4000-a000-00000000000a', 'test-a@nutriscan.invalid', 'authenticated', 'authenticated', '{"full_name":"Test A"}'),
  ('00000000-0000-4000-a000-00000000000b', 'test-b@nutriscan.invalid', 'authenticated', 'authenticated', '{"full_name":"Test B"}');

-- T1 Sign-up trigger created a profile row and a welcome notification for each user.
do $$ begin
  if (select count(*) from public.profiles
      where id in ('00000000-0000-4000-a000-00000000000a', '00000000-0000-4000-a000-00000000000b')) <> 2 then
    raise exception 'FAILED T1: profile rows were not created on sign-up';
  end if;
  if (select count(*) from public.notifications
      where user_id = '00000000-0000-4000-a000-00000000000a' and type = 'account') <> 1 then
    raise exception 'FAILED T1: welcome notification missing';
  end if;
end $$;

-- ------------------------------------------------------------------ act as USER A
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-a000-00000000000a","role":"authenticated"}', true);
set local role authenticated;

-- T2 Profile creation (user_id is filled in from the login automatically).
insert into public.allergy_profiles (id, profile_name, allergens, is_active)
values ('00000000-0000-4000-b000-0000000000a1', 'My Profile', array['Peanuts', 'Milk'], true);

-- T3 Scan history persistence.
insert into public.scan_history (allergy_profile_id, profile_name, product_name, extracted_text,
                                 detected_allergens, scan_result, analysis, ocr_confidence)
values ('00000000-0000-4000-b000-0000000000a1', 'My Profile', 'Test biscuits',
        'Ingredients: wheat flour, sugar, peanut oil', array['Peanuts'], 'red', '{"status":"red"}', 82.5);

do $$ begin
  if (select count(*) from public.allergy_profiles) <> 1 then raise exception 'FAILED T2: A cannot see own profile'; end if;
  if (select count(*) from public.scan_history) <> 1 then raise exception 'FAILED T3: A cannot see own scan'; end if;
  if (select user_id from public.scan_history limit 1) <> '00000000-0000-4000-a000-00000000000a' then
    raise exception 'FAILED T3: scan saved under the wrong user';
  end if;
end $$;

-- T4 Profile update.
update public.allergy_profiles set allergens = array['Peanuts', 'Milk', 'Sesame']
where id = '00000000-0000-4000-b000-0000000000a1';
do $$ begin
  if (select cardinality(allergens) from public.allergy_profiles where id = '00000000-0000-4000-b000-0000000000a1') <> 3 then
    raise exception 'FAILED T4: profile update was not saved';
  end if;
end $$;

-- T5 Duplicate profile names are rejected (case-insensitive).
do $$ begin
  begin
    insert into public.allergy_profiles (profile_name, allergens) values ('my profile', array['Eggs']);
    raise exception 'FAILED T5: duplicate profile name was accepted';
  exception when unique_violation then null;
  end;
end $$;

-- T6 Saved scans cannot be edited (no update policy), so the row stays unchanged.
update public.scan_history set scan_result = 'green';
do $$ begin
  if (select scan_result from public.scan_history limit 1) <> 'red' then
    raise exception 'FAILED T6: a saved scan was modified';
  end if;
end $$;

-- ------------------------------------------------------------------ act as USER B
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-a000-00000000000b","role":"authenticated"}', true);
set local role authenticated;

-- T7 User isolation: B sees none of A's rows.
do $$ begin
  if (select count(*) from public.allergy_profiles) <> 0 then raise exception 'FAILED T7: B can see A''s profiles'; end if;
  if (select count(*) from public.scan_history) <> 0 then raise exception 'FAILED T7: B can see A''s scans'; end if;
  if (select count(*) from public.notifications where user_id <> '00000000-0000-4000-a000-00000000000b') <> 0 then
    raise exception 'FAILED T7: B can see A''s notifications';
  end if;
  if (select count(*) from public.profiles) <> 1 then raise exception 'FAILED T7: B can see other users'' profiles'; end if;
end $$;

-- T8 B cannot change or delete A's data (the statements affect 0 rows).
do $$
declare n int;
begin
  update public.allergy_profiles set profile_name = 'hacked' where id = '00000000-0000-4000-b000-0000000000a1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAILED T8: B updated A''s profile'; end if;
  delete from public.allergy_profiles where id = '00000000-0000-4000-b000-0000000000a1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAILED T8: B deleted A''s profile'; end if;
  delete from public.scan_history;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAILED T8: B deleted A''s scans'; end if;
end $$;

-- T9 B cannot create rows that belong to A, or link a scan to A's profile.
do $$ begin
  begin
    insert into public.allergy_profiles (user_id, profile_name, allergens)
    values ('00000000-0000-4000-a000-00000000000a', 'Planted', array['Milk']);
    raise exception 'FAILED T9: B inserted a profile for A';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.scan_history (allergy_profile_id, extracted_text, scan_result)
    values ('00000000-0000-4000-b000-0000000000a1', 'x', 'green');
    raise exception 'FAILED T9: B linked a scan to A''s profile';
  exception when insufficient_privilege then null;
  end;
end $$;

-- T10 B cannot make A's profile active through the function.
do $$ begin
  begin
    perform public.set_active_allergy_profile('00000000-0000-4000-b000-0000000000a1');
    raise exception 'FAILED T10: B activated A''s profile';
  exception when sqlstate 'P0002' then null;
  end;
end $$;

-- ------------------------------------------------------------------ act as a logged-out visitor
reset role;
select set_config('request.jwt.claims', '{}', true);
set local role anon;

-- T11 Logged-out visitors see nothing.
do $$ begin
  if (select count(*) from public.allergy_profiles) <> 0
     or (select count(*) from public.scan_history) <> 0
     or (select count(*) from public.profiles) <> 0 then
    raise exception 'FAILED T11: anonymous visitor can read private data';
  end if;
end $$;

-- ------------------------------------------------------------------ back to USER A
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-a000-00000000000a","role":"authenticated"}', true);
set local role authenticated;

-- T12 Profile deletion keeps the saved scan (its profile link is cleared, the name snapshot stays).
delete from public.allergy_profiles where id = '00000000-0000-4000-b000-0000000000a1';
do $$ begin
  if (select count(*) from public.allergy_profiles) <> 0 then raise exception 'FAILED T12: profile was not deleted'; end if;
  if (select count(*) from public.scan_history where allergy_profile_id is null and profile_name = 'My Profile') <> 1 then
    raise exception 'FAILED T12: scan history was lost or not unlinked when the profile was deleted';
  end if;
end $$;

-- T13 Real events created notifications (profile created/updated/deleted, scan saved).
do $$ begin
  if (select count(*) from public.notifications where type = 'profile') <> 3 then
    raise exception 'FAILED T13: expected 3 profile notifications, got %',
      (select count(*) from public.notifications where type = 'profile');
  end if;
  if (select count(*) from public.notifications where type = 'scan') <> 1 then
    raise exception 'FAILED T13: scan-saved notification missing';
  end if;
end $$;

reset role;
rollback;

select 'ALL DATABASE TESTS PASSED (13 checks; test data rolled back)' as result;
