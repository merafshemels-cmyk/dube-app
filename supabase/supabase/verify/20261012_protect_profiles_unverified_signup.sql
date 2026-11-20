-- ============================================================================
-- Smoke test for migration 20261012_protect_profiles_from_unverified_signup.sql
-- Project: kablxxusmcqavttlcrqr (Dube Credit Collector)
-- Date:    2026-10-12
--
-- HOW TO RUN (pick one; NEVER point this at production):
--   Supabase CLI (a Preview Branch on a Pro org, or a dev project):
--     supabase db query --project-ref <DEV_OR_BRANCH_REF> \
--       --file supabase/verify/20261012_protect_profiles_unverified_signup.sql
--   psql:
--     psql "$DATABASE_URL" -f supabase/verify/20261012_protect_profiles_unverified_signup.sql
--
-- PREREQUISITES
--   1. A database with the full Dube schema (apply all migration files
--      EXCEPT this one, then apply this one LAST).
--   2. This script was written against the real production schema:
--      auth.users (id NOT NULL; is_sso_user/is_anonymous default false),
--      profiles(id) with UNIQUE phone, NO FK from profiles to auth.users
--      (orphan rows created below are legal), and shops/transactions/
--      payments FK to profiles(id) ON UPDATE CASCADE.
--
-- BEHAVIOR
--   Prints PASS lines per scenario and RAISE EXCEPTIONs (exit != 0) on the
--   first failure. Everything runs inside one transaction that ROLLS BACK at
--   the end, so the dev database is left unchanged and the script is re-runnable.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  live_id       CONSTANT uuid := '10000000-0000-4000-8000-000000000001';
  fresh_id      CONSTANT uuid := '10000000-0000-4000-8000-000000000002';
  nophone_id    CONSTANT uuid := '10000000-0000-4000-8000-000000000003';
  shopper_id    CONSTANT uuid := '10000000-0000-4000-8000-000000000004';
  dup_phone_id  CONSTANT uuid := '10000000-0000-4000-8000-000000000005';
  orphan_uv_id  CONSTANT uuid := '10000000-0000-4000-8000-00000000000a'; -- phone 251970000001, no auth user
  claim_id      CONSTANT uuid := '10000000-0000-4000-8000-00000000000b';
  orphan_vr_id  CONSTANT uuid := '10000000-0000-4000-8000-00000000000c'; -- phone 251970000002, no auth user
  verified_id   CONSTANT uuid := '10000000-0000-4000-8000-00000000000d';
  serverphone_id CONSTANT uuid := '10000000-0000-4000-8000-00000000000e';

  v_shop_id uuid;
  v_count   int;
  v_name    text;
  v_phone   text;
BEGIN

  -- ------------------------------------------------------------------
  -- ARRANGE
  -- ------------------------------------------------------------------
  -- Live account: an auth user whose trigger creates a profile.
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, created_at, updated_at)
  VALUES (live_id, 'authenticated', 'authenticated',
          '251970000000@dube.app', 'x', now(),
          '{"provider":"email","providers":["email"]}',
          '{"phone":"251970000000","full_name":"Live Owner",
            "object_type":"customer","is_shopper":false}',
          now(), now());
  SELECT count(*) INTO v_count FROM public.profiles WHERE id = live_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'fixture: live profile missing'; END IF;

  -- Orphan profile (no auth.users row) + its data, to prove adoption cascades.
  INSERT INTO public.profiles (id, full_name, phone, object_type, is_shopper)
  VALUES (orphan_uv_id, 'Legacy Orphan', '251970000001', 'customer', false);
  INSERT INTO public.shops (owner_id, shop_name)
  VALUES (orphan_uv_id, 'Orphan Shop') RETURNING id INTO v_shop_id;
  INSERT INTO public.transactions (shop_id, customer_id, customer_phone)
  VALUES (v_shop_id, orphan_uv_id, '251970000001');
  INSERT INTO public.payments (shop_id, amount, customer_id)
  VALUES (v_shop_id, 100, orphan_uv_id);

  -- A second orphan (for the verified-phone adoption scenario).
  INSERT INTO public.profiles (id, full_name, phone, object_type, is_shopper)
  VALUES (orphan_vr_id, 'Verified Orphan', '251970000002', 'customer', false);

  -- ------------------------------------------------------------------
  -- S1: unverified signup, BRAND-NEW phone -> fresh profile, canonical phone
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, phone_confirmed_at,
                          created_at, updated_at)
  VALUES (fresh_id, 'authenticated', 'authenticated',
          '251970000009@dube.app', 'x', now(),
          '{"provider":"email","providers":["email"]}',
          '{"phone":"251970000009","full_name":"Fresh Customer",
            "object_type":"customer","is_shopper":false}',
          NULL, now(), now());
  SELECT phone, full_name INTO v_phone, v_name
  FROM public.profiles WHERE id = fresh_id;
  IF v_phone <> '251970000009' THEN
    RAISE EXCEPTION 'S1 FAIL: stored phone is % (want 251970000009)', v_phone;
  END IF;
  IF v_name <> 'Fresh Customer' THEN
    RAISE EXCEPTION 'S1 FAIL: stored full_name is %', v_name;
  END IF;
  RAISE NOTICE 'PASS S1: brand-new unverified phone creates a fresh profile with the canonical phone';

  -- ------------------------------------------------------------------
  -- S2: unverified signup on an ORPHAN phone -> rejected, nothing adopted
  -- ------------------------------------------------------------------
  BEGIN
    INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                            email_confirmed_at, raw_app_meta_data,
                            raw_user_meta_data, phone_confirmed_at,
                            created_at, updated_at)
    VALUES (claim_id, 'authenticated', 'authenticated',
            '251970000001@dube.app', 'x', now(),
            '{"provider":"email","providers":["email"]}',
            '{"phone":"251970000001","full_name":"Sneaky Claim",
              "object_type":"customer","is_shopper":false}',
            NULL, now(), now());
    RAISE EXCEPTION 'S2 FAIL: unverified signup on an orphan phone unexpectedly succeeded';
  EXCEPTION WHEN others THEN
    IF SQLSTATE <> '23505' THEN
      RAISE EXCEPTION 'S2 FAIL: unexpected error % signing up: %', SQLSTATE, sqlerrm;
    END IF;
  END;
  SELECT count(*) INTO v_count FROM auth.users WHERE id = claim_id;
  IF v_count <> 0 THEN RAISE EXCEPTION 'S2 FAIL: auth user row created for the rejected signup'; END IF;
  SELECT count(*) INTO v_count FROM public.profiles WHERE id = orphan_uv_id AND phone = '251970000001';
  IF v_count <> 1 THEN RAISE EXCEPTION 'S2 FAIL: orphan profile was modified'; END IF;
  SELECT count(*) INTO v_count FROM public.transactions WHERE customer_id = orphan_uv_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S2 FAIL: orphan transactions were modified'; END IF;
  RAISE NOTICE 'PASS S2: unverified signup on an orphan phone aborted (23505); orphan data untouched';

  -- ------------------------------------------------------------------
  -- S3: unverified signup on a LIVE phone -> still rejected, live data intact
  -- ------------------------------------------------------------------
  BEGIN
    INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                            email_confirmed_at, raw_app_meta_data,
                            raw_user_meta_data, phone_confirmed_at,
                            created_at, updated_at)
    VALUES (dup_phone_id, 'authenticated', 'authenticated',
            '251970000000@dube.app', 'x', now(),
            '{"provider":"email","providers":["email"]}',
            '{"phone":"251970000000","full_name":"Duplicate",
              "object_type":"customer","is_shopper":false}',
            NULL, now(), now());
    RAISE EXCEPTION 'S3 FAIL: duplicate live-phone signup unexpectedly succeeded';
  EXCEPTION WHEN others THEN
    IF SQLSTATE <> '23505' THEN
      RAISE EXCEPTION 'S3 FAIL: unexpected error % for duplicate live phone: %', SQLSTATE, sqlerrm;
    END IF;
  END;
  SELECT count(*) INTO v_count
  FROM public.profiles WHERE id = live_id AND phone = '251970000000' AND full_name = 'Live Owner';
  IF v_count <> 1 THEN RAISE EXCEPTION 'S3 FAIL: live account data was modified'; END IF;
  RAISE NOTICE 'PASS S3: duplicate signup on a live phone still rejected (23505); live account intact';

  -- ------------------------------------------------------------------
  -- S4: server claim (raw_app_meta_data.claim_phone) on an orphan -> ADOPTS + cascades
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, phone_confirmed_at,
                          created_at, updated_at)
  VALUES (claim_id, 'authenticated', 'authenticated',
          '251970000001@dube.app', 'x', now(),
          '{"provider":"email","providers":["email"],"claim_phone":"true"}',
          '{"phone":"251970000001","full_name":"Verified Claimer",
            "object_type":"customer","is_shopper":false}',
          NULL, now(), now());
  SELECT count(*) INTO v_count FROM public.profiles WHERE id = claim_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S4 FAIL: profile was not adopted onto claim_id'; END IF;
  SELECT count(*) INTO v_count FROM public.profiles WHERE id = orphan_uv_id;
  IF v_count <> 0 THEN RAISE EXCEPTION 'S4 FAIL: old orphan profile id still present'; END IF;
  SELECT count(*) INTO v_count FROM public.shops WHERE owner_id = claim_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S4 FAIL: shop did not cascade to claim_id'; END IF;
  SELECT count(*) INTO v_count FROM public.transactions WHERE customer_id = claim_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S4 FAIL: transaction did not cascade to claim_id'; END IF;
  SELECT count(*) INTO v_count FROM public.payments WHERE customer_id = claim_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S4 FAIL: payment did not cascade to claim_id'; END IF;
  SELECT full_name INTO v_name FROM public.profiles WHERE id = claim_id;
  IF v_name <> 'Verified Claimer' THEN
    RAISE EXCEPTION 'S4 FAIL: adopted profile full_name is %', v_name;
  END IF;
  RAISE NOTICE 'PASS S4: claim_phone adoption re-keys the orphan profile; shops/transactions/payments cascade';

  -- ------------------------------------------------------------------
  -- S5: phone_confirmed_at (real phone verification) on an orphan -> ADOPTS
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, phone, phone_confirmed_at,
                          created_at, updated_at)
  VALUES (verified_id, 'authenticated', 'authenticated',
          '251970000002@dube.app', 'x', now(),
          '{"provider":"phone","providers":["phone"]}',
          '{"full_name":"Verified Phone User","object_type":"customer","is_shopper":false}',
          '+251970000002', now(), now(), now());
  SELECT count(*) INTO v_count
  FROM public.profiles WHERE id = verified_id AND phone = '251970000002';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'S5 FAIL: verified-phone signup did not adopt the orphan';
  END IF;
  RAISE NOTICE 'PASS S5: phone_confirmed_at signup adopts the orphan using the server-side phone';

  -- ------------------------------------------------------------------
  -- S6: server phone (NEW.phone) overrides a conflicting metadata phone
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, phone, phone_confirmed_at,
                          created_at, updated_at)
  VALUES (serverphone_id, 'authenticated', 'authenticated',
          '251970000003@dube.app', 'x', now(),
          '{"provider":"phone","providers":["phone"]}',
          '{"phone":"251999999999","full_name":"Server Phone","object_type":"customer","is_shopper":false}',
          '+251970000003', now(), now(), now());
  SELECT phone INTO v_phone FROM public.profiles WHERE id = serverphone_id;
  IF v_phone <> '251970000003' THEN
    RAISE EXCEPTION 'S6 FAIL: stored phone is % (want server-side 251970000003)', v_phone;
  END IF;
  RAISE NOTICE 'PASS S6: NEW.phone wins over conflicting metadata phone';

  -- ------------------------------------------------------------------
  -- S7: no-phone signup -> profile with NULL phone
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, created_at, updated_at)
  VALUES (nophone_id, 'authenticated', 'authenticated',
          'someone@example.com', 'x', now(),
          '{"provider":"email","providers":["email"]}',
          '{"full_name":"No Phone User","object_type":"customer","is_shopper":false}',
          now(), now());
  SELECT phone INTO v_phone FROM public.profiles WHERE id = nophone_id;
  IF v_phone IS NOT NULL THEN
    RAISE EXCEPTION 'S7 FAIL: no-phone signup stored phone %', v_phone;
  END IF;
  RAISE NOTICE 'PASS S7: no-phone signup creates a profile with NULL phone';

  -- ------------------------------------------------------------------
  -- S8: shopper signup auto-creates a shop
  -- ------------------------------------------------------------------
  INSERT INTO auth.users (id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_app_meta_data,
                          raw_user_meta_data, phone_confirmed_at,
                          created_at, updated_at)
  VALUES (shopper_id, 'authenticated', 'authenticated',
          '251970000004@dube.app', 'x', now(),
          '{"provider":"email","providers":["email"]}',
          '{"phone":"251970000004","full_name":"Shop Keeper",
            "object_type":"shopper","is_shopper":true}',
          NULL, now(), now());
  SELECT count(*) INTO v_count FROM public.shops WHERE owner_id = shopper_id;
  IF v_count <> 1 THEN RAISE EXCEPTION 'S8 FAIL: shopper shop was not auto-created'; END IF;
  RAISE NOTICE 'PASS S8: shopper signup auto-creates a shop';

  RAISE NOTICE 'ALL 8 SCENARIOS PASSED under migration 20261012_protect_profiles_from_unverified_signup';
END;
$$;

ROLLBACK;