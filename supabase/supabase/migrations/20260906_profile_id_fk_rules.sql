-- ============================================================================
-- Profile foreign keys: adoption + safe deletion rules
-- ============================================================================
-- Applied to the project via apply_migration on 2026-09-06.
--
-- Two requirements drove this:
--
-- 1. ADOPTION (ON UPDATE CASCADE): `handle_new_user` re-IDs a legacy orphan
--    profile (UPDATE profiles SET id = NEW.id) so a fresh signup inherits its
--    shop / customers / transactions / history instead of failing on the
--    profiles_phone_key unique constraint. Every table that references
--    profiles(id) must then follow the new id (ON UPDATE CASCADE), otherwise
--    the adoption aborts with a foreign-key violation and GoTrue returns
--    "Database error saving new user".
--
-- 2. SAFE DELETION (ON DELETE SET NULL): account deletion must sever links to
--    shop financial records, never destroy them. The RPC `delete_account_data`
--    explicitly nulls these columns first, so the FKs only need to be
--    permissive; personal data (device_tokens, notifications) is deleted by
--    the RPC and cascades here.
--
-- Supersedes the FK rules from 20260813_safe_account_deletion_foreign_keys.
-- ============================================================================

-- Ownership / financial records: follow the adopted id, survive deletion
ALTER TABLE public.shops
  DROP CONSTRAINT shops_owner_id_fkey,
  ADD CONSTRAINT shops_owner_id_fkey
    FOREIGN KEY (owner_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE SET NULL;

ALTER TABLE public.customers
  DROP CONSTRAINT customers_user_id_fkey,
  ADD CONSTRAINT customers_user_id_fkey
    FOREIGN KEY (user_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  DROP CONSTRAINT customers_profile_id_fkey,
  ADD CONSTRAINT customers_profile_id_fkey
    FOREIGN KEY (profile_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE SET NULL;

ALTER TABLE public.transactions
  DROP CONSTRAINT transactions_customer_id_fkey,
  ADD CONSTRAINT transactions_customer_id_fkey
    FOREIGN KEY (customer_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE SET NULL;

ALTER TABLE public.payments
  DROP CONSTRAINT payments_customer_id_fkey,
  ADD CONSTRAINT payments_customer_id_fkey
    FOREIGN KEY (customer_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE SET NULL;

-- Personal data: follow the adopted id, removed with the profile
ALTER TABLE public.device_tokens
  DROP CONSTRAINT device_tokens_user_id_fkey,
  ADD CONSTRAINT device_tokens_user_id_fkey
    FOREIGN KEY (user_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE CASCADE;

ALTER TABLE public.notifications
  DROP CONSTRAINT notifications_user_id_fkey,
  ADD CONSTRAINT notifications_user_id_fkey
    FOREIGN KEY (user_id) REFERENCES public.profiles (id)
    ON UPDATE CASCADE ON DELETE CASCADE;