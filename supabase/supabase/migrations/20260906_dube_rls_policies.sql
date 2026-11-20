-- ============================================================================
-- Dube backend: Row Level Security policies
-- ============================================================================
-- Reconstructed on 2026-09-06 for project kablxxusmcqavttlcrqr.
-- Every table has RLS enabled; these policies define who may read/write what.
-- Shop-scoped data (transactions/payments) uses public.is_shop_owner() for the
-- owner side and customer_id = auth.uid() for the customer side.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- profiles: users manage only their own row.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own ON public.profiles
  FOR SELECT TO authenticated
  USING (id = auth.uid());

DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- ---------------------------------------------------------------------------
-- notifications: users read/acknowledge only their own.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS notifications_select_own ON public.notifications;
CREATE POLICY notifications_select_own ON public.notifications
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS notifications_update_own ON public.notifications;
CREATE POLICY notifications_update_own ON public.notifications
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- device_tokens: users manage only their own device registrations.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS device_tokens_select_own ON public.device_tokens;
CREATE POLICY device_tokens_select_own ON public.device_tokens
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_insert_own ON public.device_tokens;
CREATE POLICY device_tokens_insert_own ON public.device_tokens
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_update_own ON public.device_tokens;
CREATE POLICY device_tokens_update_own ON public.device_tokens
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_delete_own ON public.device_tokens;
CREATE POLICY device_tokens_delete_own ON public.device_tokens
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- shops: an owner sees their own shop (and, for customer embeds, a shop they
-- have paid at). The app never creates shops client-side.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS shops_select_owner ON public.shops;
CREATE POLICY shops_select_owner ON public.shops
  FOR SELECT TO authenticated
  USING (
    owner_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.payments p
      WHERE p.shop_id = shops.id AND p.customer_id = auth.uid()
    )
    OR EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.shop_id = shops.id AND t.customer_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- customers: an owner sees their own shop's customer ledger rows.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS customers_select_owner ON public.customers;
CREATE POLICY customers_select_owner ON public.customers
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- transactions: owners manage their shop's sales; customers read their own.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS transactions_select ON public.transactions;
CREATE POLICY transactions_select ON public.transactions
  FOR SELECT TO authenticated
  USING (
    public.is_shop_owner(shop_id) OR customer_id = auth.uid()
  );

DROP POLICY IF EXISTS transactions_insert_owner ON public.transactions;
CREATE POLICY transactions_insert_owner ON public.transactions
  FOR INSERT TO authenticated
  WITH CHECK (public.is_shop_owner(shop_id));

DROP POLICY IF EXISTS transactions_update_owner ON public.transactions;
CREATE POLICY transactions_update_owner ON public.transactions
  FOR UPDATE TO authenticated
  USING (public.is_shop_owner(shop_id))
  WITH CHECK (public.is_shop_owner(shop_id));

DROP POLICY IF EXISTS transactions_delete_owner ON public.transactions;
CREATE POLICY transactions_delete_owner ON public.transactions
  FOR DELETE TO authenticated
  USING (public.is_shop_owner(shop_id));

-- ---------------------------------------------------------------------------
-- payments: owners manage their shop's payments; customers read their own.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS payments_select ON public.payments;
CREATE POLICY payments_select ON public.payments
  FOR SELECT TO authenticated
  USING (
    public.is_shop_owner(shop_id) OR customer_id = auth.uid()
  );

DROP POLICY IF EXISTS payments_insert_owner ON public.payments;
CREATE POLICY payments_insert_owner ON public.payments
  FOR INSERT TO authenticated
  WITH CHECK (public.is_shop_owner(shop_id));

-- ---------------------------------------------------------------------------
-- otp_verifications / app_config / credits / users / rls_test_results remain
-- locked (no policies): only security-DEFINER functions may touch them.
-- ---------------------------------------------------------------------------