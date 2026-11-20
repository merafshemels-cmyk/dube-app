-- ============================================================================
-- Safe account deletion: foreign key hardening
-- ============================================================================
-- Applied to the project via apply_migration on 2026-08-13.
-- Remote migration id: 20260813safe_account_deletion_foreign_keys
--
-- Prevent CASCADE deletes that would destroy shop-owned financial records when
-- a profile / auth user is removed.
--
-- Before this migration:
--   * payments.customer_id  -> profiles ON DELETE CASCADE  (deleted shop
--     payment ledger rows when a customer account was removed)
--   * shops.owner_id        -> profiles ON DELETE CASCADE  (deleted the shop
--     and, transitively, every transaction + payment + notification it owns)
--   * customers.user_id     -> profiles ON DELETE CASCADE  (deleted a shop
--     owner's customer ledger and its credits)
--
-- After: all three become ON DELETE SET NULL so deleting a profile only severs
-- the link and every financial record is preserved.
-- ============================================================================

-- 1. payments.customer_id: preserve shop payment ledger on profile delete
ALTER TABLE public.payments DROP CONSTRAINT payments_customer_id_fkey;
ALTER TABLE public.payments
  ADD CONSTRAINT payments_customer_id_fkey
  FOREIGN KEY (customer_id) REFERENCES public.profiles (id) ON DELETE SET NULL;

-- 2. shops.owner_id: orphan the shop instead of destroying its history
ALTER TABLE public.shops DROP CONSTRAINT shops_owner_id_fkey;
ALTER TABLE public.shops ALTER COLUMN owner_id DROP NOT NULL;
ALTER TABLE public.shops
  ADD CONSTRAINT shops_owner_id_fkey
  FOREIGN KEY (owner_id) REFERENCES public.profiles (id) ON DELETE SET NULL;

-- 3. customers.user_id: preserve a shop's customer ledger on owner delete
ALTER TABLE public.customers DROP CONSTRAINT customers_user_id_fkey;
ALTER TABLE public.customers ALTER COLUMN user_id DROP NOT NULL;
ALTER TABLE public.customers
  ADD CONSTRAINT customers_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES public.profiles (id) ON DELETE SET NULL;
