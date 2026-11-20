-- ============================================================================
-- Protect existing profiles from unverified phone signups
-- Project: kablxxusmcqavttlcrqr   (Dube Credit Collector)
-- Date:    2026-10-12
-- ============================================================================
-- PROBLEM
--   handle_new_user() adopts an existing "orphan" profile (a profiles row whose
--   auth user no longer exists) whenever a brand-new signup supplies the same
--   phone in raw_user_meta_data. Phone signups are currently UNVERIFIED:
--   Supabase Phone auth is disabled and the derived `<phone>@dube.app` emails
--   auto-confirm. Because clients can write any value into raw_user_meta_data,
--   anyone could register with a number that already has an orphan profile and
--   instantly own that profile's credit history. Adoption re-keys the profile's
--   `id` (ON UPDATE CASCADE follows to shops, transactions, payments,
--   notifications), so this is a full identity/history takeover, not a cosmetic
--   conflict.
--
-- FIX
--   Adoption now requires a SERVER-SIDE verification signal ONLY:
--     * NEW.phone_confirmed_at IS NOT NULL
--         (a real Supabase Phone OTP verification of the registered number), or
--     * raw_app_meta_data->>'claim_phone' = 'true'
--         (raw_app_meta_data can only be written by the admin API / edge
--          functions; the public signup client can never set it, unlike
--          raw_user_meta_data).
--   NEW.email_confirmed_at is DELIBERATELY not accepted: with mailer_autoconfirm
--   enabled every unverified derived-email signup has it set, so it proves
--   nothing about phone ownership.
--
-- BEHAVIOR AFTER THIS CHANGE
--   * Unverified signup whose phone matches an orphan profile -> the
--     profiles_phone_key unique violation aborts the signup (rolled back, no
--     auth user created, orphan data untouched). Nothing is adopted or
--     reassigned.
--   * New phones behave exactly as before (fresh profile + shop for shoppers).
--   * Phones already attached to a live account still fail with the same
--     duplicate rejection.
--   * A future verified flow (SMS OTP or an admin-mediated claim_phone flag set
--     by a server that proved ownership) can re-enable adoption for the
--     legitimate owner.
--
-- REVIEW BEFORE DEPLOYING
--   1. Apply to a scratch / dev branch first. Confirm a signup for a phone that
--      matches an orphan profile now FAILS instead of adopting, and that an
--      existing live account's data is untouched.
--   2. This migration rewrites NO data: it only replaces the function body and
--      recreates the identical trigger. All existing users, profiles, shops,
--      transactions, payments, notifications and relationships are preserved.
--   3. If you later re-enable claim-by-phone, ONLY set claim_phone from a
--      server-side (admin/edge) flow that verified ownership. Never expose it
--      to clients.
--
-- PARITY WITH THE OLD FUNCTION
--   * App signups send a canonical '2519...' phone in raw_user_meta_data; the
--     stored profile.phone is byte-for-byte identical to before this change.
--   * A legacy/3rd-party client that sent a non-canonical format (e.g. '09...')
--     now stores the canonical '2519...' form instead of the raw string. Every
--     lookup/link already normalizes both sides, so behavior is preserved (and
--     the stored key is consistent with the app's contract).
--   * No-phone email signups still create a profile with phone = NULL.
--   * Precedence for the phone value: auth.phone (server-side, e.g. an OTP
--     verified number from the Phone provider) beats raw_user_meta_data.phone.
--     Both are normalized exactly once via normalize_phone (which returns ''
--     for NULL/empty, hence the coalesce-then-normalize order above).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  meta JSONB := COALESCE(NEW.raw_user_meta_data, '{}'::jsonb);
  -- NOTE: normalize_phone(NULL) returns '' (never NULL), so we must coalesce
  -- the RAW inputs FIRST and normalize the result exactly once. Coalescing
  -- the normalized values (the prior draft) made the first branch swallow
  -- the metadata fallback, because NEW.phone is NULL on every current signup
  -- and normalize_phone(NULL) = '' — every profile would have been created
  -- with phone = NULL.
  phone_meta TEXT := COALESCE(NEW.phone, meta->>'phone');
  phone_val TEXT := NULLIF(public.normalize_phone(phone_meta), '');
  full_name_val TEXT := COALESCE(meta->>'full_name', '');
  role_val public.user_role := CASE
                                  WHEN meta->>'object_type' = 'shopper'
                                  THEN 'shopper'::public.user_role
                                  ELSE 'customer'::public.user_role
                                END;
  is_shopper_val BOOLEAN := COALESCE((meta->>'is_shopper')::boolean, false);
  -- Server-side verification signals ONLY. Client-written raw_user_meta_data
  -- is never accepted as proof of phone ownership.
  phone_verified BOOLEAN := NEW.phone_confirmed_at IS NOT NULL;
  server_claim BOOLEAN := COALESCE(
                            (NEW.raw_app_meta_data->>'claim_phone')::boolean,
                            false
                          );
  can_adopt BOOLEAN := phone_verified OR server_claim;
  existing_uuid uuid;
BEGIN
  IF can_adopt THEN
    SELECT id INTO existing_uuid
    FROM public.profiles
    WHERE id <> NEW.id
      AND phone = phone_val
      AND NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = public.profiles.id)
      AND NOT EXISTS (SELECT 1 FROM public.profiles p2 WHERE p2.id = NEW.id)
    LIMIT 1;
  END IF;

  IF existing_uuid IS NOT NULL THEN
    UPDATE public.profiles
    SET id = NEW.id,
        full_name = full_name_val,
        phone = phone_val,
        object_type = role_val,
        is_shopper = is_shopper_val,
        updated_at = now()
    WHERE id = existing_uuid;
  ELSE
    INSERT INTO public.profiles (id, full_name, phone, object_type, is_shopper)
    VALUES (NEW.id, full_name_val, phone_val, role_val, is_shopper_val)
    ON CONFLICT (id) DO UPDATE SET
      full_name = EXCLUDED.full_name,
      phone = EXCLUDED.phone,
      object_type = EXCLUDED.object_type,
      is_shopper = EXCLUDED.is_shopper,
      updated_at = now();
  END IF;

  IF is_shopper_val AND NOT EXISTS (
    SELECT 1 FROM public.shops WHERE owner_id = NEW.id
  ) THEN
    INSERT INTO public.shops (owner_id, shop_name)
    VALUES (
      NEW.id,
      CASE WHEN length(full_name_val) = 0
                OR full_name_val = NEW.email
                OR full_name_val = phone_val
           THEN 'My Shop'
           ELSE full_name_val
      END
    );
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  BEFORE INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();