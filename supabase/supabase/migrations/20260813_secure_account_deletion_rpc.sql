-- ============================================================================
-- Secure self-service account deletion RPC
-- ============================================================================
-- Applied to the project via apply_migration on 2026-08-13.
-- Remote migration id: 20260813secure_account_deletion_rpc
--
-- The Flutter client calls:  SELECT public.delete_account_data();
-- (no parameters — the target user is ALWAYS derived from the authenticated
--  session via auth.uid(), never from client-supplied input)
--
-- SECURITY PROPERTIES
--   * SECURITY DEFINER, owned by postgres, search_path pinned to public, pg_temp
--   * no parameters -> impossible for a caller to target another user's id
--   * EXECUTE granted ONLY to `authenticated` (revoked from PUBLIC / anon)
--   * every table touched is enumerated explicitly (no dynamic SQL)
--   * all references are schema-qualified so a malicious search_path entry
--     cannot hijack object resolution
--
-- DATA HANDLING (per table)
--   Deleted (personal data):         notifications, device_tokens,
--                                    otp_verifications, profiles
--   Severed, NOT deleted (financial): transactions.customer_id,
--                                    payments.customer_id,
--                                    customers.profile_id
--   Orphaned, NOT deleted (business): shops.owner_id, customers.user_id
--   Deleted:                         auth.users (the authentication account)
--
-- The whole body runs in a single transaction: if anything fails, nothing is
-- changed (no partial deletion).
--
-- NOTE: after CREATE FUNCTION the Supabase platform re-grants EXECUTE to anon
-- automatically; run the REVOKE below again whenever the function is replaced.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.delete_account_data()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  _user_id uuid;
  _phone   text;
BEGIN
  -- The authenticated user is derived from the JWT in the request. The client
  -- cannot influence which account is deleted.
  _user_id := auth.uid();
  IF _user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated. Cannot delete account.'
      USING ERRCODE = 'PGRST204';
  END IF;

  -- Capture the user's own phone before the profile is removed so any
  -- phone-keyed verification records can be purged too.
  SELECT phone INTO _phone FROM public.profiles WHERE id = _user_id;

  -- 1) Personal data — deleted outright.
  DELETE FROM public.notifications WHERE user_id = _user_id;
  DELETE FROM public.device_tokens WHERE user_id = _user_id;
  IF _phone IS NOT NULL THEN
    DELETE FROM public.otp_verifications WHERE phone = _phone;
  END IF;

  -- 2) Financial records belonging to shops — only the personal link is
  --    severed; the ledger rows (customer_name/customer_phone/amounts) stay
  --    intact for the shop's accounting history.
  UPDATE public.payments     SET customer_id = NULL WHERE customer_id = _user_id;
  UPDATE public.transactions SET customer_id = NULL WHERE customer_id = _user_id;
  UPDATE public.customers    SET profile_id  = NULL WHERE profile_id  = _user_id;

  -- 3) Shop-owner case: the shop and its customer ledger are business records.
  --    They are preserved (orphaned) rather than deleted.
  UPDATE public.shops     SET owner_id = NULL WHERE owner_id = _user_id;
  UPDATE public.customers SET user_id  = NULL WHERE user_id  = _user_id;

  -- 4) Personal account data.
  DELETE FROM public.profiles WHERE id = _user_id;

  -- 5) The authentication account. FK cascade cleans auth identities/sessions.
  DELETE FROM auth.users WHERE id = _user_id;

  RETURN;
END;
$$;

-- Restrict execution: only authenticated users may self-delete.
REVOKE ALL ON FUNCTION public.delete_account_data() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_account_data() FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_account_data() TO authenticated;
