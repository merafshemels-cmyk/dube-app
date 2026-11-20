-- ============================================================================
-- Dube backend: upsert RPCs, notification triggers, account deletion
-- ============================================================================
-- Reconstructed on 2026-09-06 for project kablxxusmcqavttlcrqr.
-- Includes the two idempotency-keyed RPCs the offline sync loop depends on
-- (upsert_transaction / upsert_payment), the push-notification triggers, and
-- the self-service account deletion RPC.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Ensure pg_net is available for the best-effort FCM callback.
-- ---------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pg_net;

-- ---------------------------------------------------------------------------
-- upsert_transaction: idempotent credit-sale upsert keyed by idempotency_key.
-- Only the shop owner may upsert into their shop. Returns the final row.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_transaction(
  p_idempotency_key uuid,
  p_shop_id uuid,
  p_customer_phone text DEFAULT '',
  p_customer_name text DEFAULT '',
  p_product_name text DEFAULT '',
  p_quantity numeric DEFAULT 1,
  p_unit_price numeric DEFAULT 0,
  p_due_date date DEFAULT NULL,
  p_notes text DEFAULT NULL
)
RETURNS SETOF public.transactions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT public.is_shop_owner(p_shop_id) THEN
    RAISE EXCEPTION 'shop not owned by the current user'
      USING ERRCODE = '42501';
  END IF;

  SELECT id INTO v_id
  FROM public.transactions
  WHERE idempotency_key = p_idempotency_key
  LIMIT 1;

  IF v_id IS NULL THEN
    INSERT INTO public.transactions (
      shop_id, customer_phone, customer_name, product_name,
      quantity, unit_price, total_price, due_date, notes, idempotency_key
    )
    VALUES (
      p_shop_id,
      public.normalize_phone(p_customer_phone),
      p_customer_name,
      p_product_name,
      p_quantity,
      p_unit_price,
      p_quantity * p_unit_price,
      p_due_date,
      NULLIF(p_notes, ''),
      p_idempotency_key
    )
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.transactions
    SET customer_name = p_customer_name,
        product_name  = p_product_name,
        quantity      = p_quantity,
        unit_price    = p_unit_price,
        total_price   = p_quantity * p_unit_price,
        due_date      = p_due_date,
        notes         = NULLIF(p_notes, ''),
        updated_at    = now()
    WHERE id = v_id;
  END IF;

  RETURN QUERY SELECT t.* FROM public.transactions t WHERE t.id = v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- upsert_payment: idempotent payment upsert keyed by idempotency_key.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_payment(
  p_idempotency_key uuid,
  p_shop_id uuid,
  p_amount numeric,
  p_payment_method text DEFAULT 'cash',
  p_customer_id uuid DEFAULT NULL,
  p_customer_phone text DEFAULT '',
  p_customer_name text DEFAULT '',
  p_notes text DEFAULT NULL
)
RETURNS SETOF public.payments
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT public.is_shop_owner(p_shop_id) THEN
    RAISE EXCEPTION 'shop not owned by the current user'
      USING ERRCODE = '42501';
  END IF;

  IF p_payment_method NOT IN ('cash', 'other') THEN
    RAISE EXCEPTION 'invalid payment method'
      USING ERRCODE = '22023';
  END IF;

  SELECT id INTO v_id
  FROM public.payments
  WHERE idempotency_key = p_idempotency_key
  LIMIT 1;

  IF v_id IS NULL THEN
    INSERT INTO public.payments (
      shop_id, customer_id, customer_phone, customer_name,
      amount, payment_method, notes, idempotency_key
    )
    VALUES (
      p_shop_id,
      p_customer_id,
      public.normalize_phone(p_customer_phone),
      p_customer_name,
      p_amount,
      p_payment_method,
      NULLIF(p_notes, ''),
      p_idempotency_key
    )
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.payments
    SET amount         = p_amount,
        payment_method = p_payment_method,
        notes          = NULLIF(p_notes, ''),
        updated_at     = now()
    WHERE id = v_id;
  END IF;

  RETURN QUERY SELECT p.* FROM public.payments p WHERE p.id = v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- notify_transaction_push: insert a notification row for a new sale or a
-- pay-off, and fan out a best-effort FCM callback via pg_net.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_transaction_push()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_secret text;
  v_url constant text := 'https://kablxxusmcqavttlcrqr.supabase.co/functions/v1/notify-transaction';
  v_type text;
  v_shop_name text;
BEGIN
  -- Only notify customers who have an account (linked profile).
  IF new.customer_id IS NULL THEN
    RETURN new;
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_type := 'transaction_created';
  ELSIF TG_OP = 'UPDATE'
        AND old.payment_status IS DISTINCT FROM 'paid'
        AND new.payment_status = 'paid' THEN
    v_type := 'payment_received';
  ELSE
    -- Other updates (edits, retro-linking of previously unlinked sales) do not
    -- create notifications.
    RETURN new;
  END IF;

  SELECT shop_name INTO v_shop_name
  FROM public.shops
  WHERE id = new.shop_id;

  INSERT INTO public.notifications
    (user_id, type, shop_id, shop_name, amount, product_name, transaction_id)
  VALUES
    (new.customer_id, v_type, new.shop_id, coalesce(v_shop_name, ''),
     new.total_price,
     CASE WHEN v_type = 'transaction_created' THEN new.product_name END,
     new.id);

  SELECT value INTO v_secret
  FROM public.app_config
  WHERE key = 'fcm_push_secret';

  IF v_secret IS NULL THEN
    RETURN new;
  END IF;

  BEGIN
    PERFORM net.http_post(
      url := v_url,
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_secret
      ),
      body := jsonb_build_object('transaction_id', new.id, 'type', v_type)
    );
  EXCEPTION WHEN others THEN
    -- A push failure must never block or lose the sale.
    NULL;
  END;

  RETURN new;
END;
$$;

-- ---------------------------------------------------------------------------
-- notify_payment_push: insert a notification row for a recorded payment.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_payment_push()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_shop_name text;
BEGIN
  IF new.customer_id IS NULL THEN
    RETURN new;
  END IF;

  SELECT shop_name INTO v_shop_name
  FROM public.shops
  WHERE id = new.shop_id;

  INSERT INTO public.notifications
    (user_id, type, shop_id, shop_name, amount, payment_id)
  VALUES
    (new.customer_id, 'payment_received', new.shop_id, coalesce(v_shop_name, ''),
     new.amount, new.id);

  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS notify_transaction_push ON public.transactions;
CREATE TRIGGER notify_transaction_push
  AFTER INSERT OR UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.notify_transaction_push();

DROP TRIGGER IF EXISTS notify_payment_push ON public.payments;
CREATE TRIGGER notify_payment_push
  AFTER INSERT ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.notify_payment_push();

-- ---------------------------------------------------------------------------
-- delete_account_data: self-service account deletion (no parameters, the
-- target is always the authenticated session). EXECUTE for authenticated only.
-- ---------------------------------------------------------------------------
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
  _user_id := auth.uid();
  IF _user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated. Cannot delete account.'
      USING ERRCODE = 'PGRST204';
  END IF;

  SELECT phone INTO _phone FROM public.profiles WHERE id = _user_id;

  -- 1) Personal data — deleted outright.
  DELETE FROM public.notifications WHERE user_id = _user_id;
  DELETE FROM public.device_tokens WHERE user_id = _user_id;
  IF _phone IS NOT NULL THEN
    DELETE FROM public.otp_verifications WHERE phone = _phone;
  END IF;

  -- 2) Financial records belonging to shops — the personal link is severed;
  --    ledger rows (customer_name/customer_phone/amounts) stay intact.
  UPDATE public.payments     SET customer_id = NULL WHERE customer_id = _user_id;
  UPDATE public.transactions SET customer_id = NULL WHERE customer_id = _user_id;
  UPDATE public.customers    SET profile_id  = NULL WHERE profile_id  = _user_id;

  -- 3) Shop-owner case: shop and ledger are business records — orphaned.
  UPDATE public.shops     SET owner_id = NULL WHERE owner_id = _user_id;
  UPDATE public.customers SET user_id  = NULL WHERE user_id  = _user_id;

  -- 4) Personal account data.
  DELETE FROM public.profiles WHERE id = _user_id;

  -- 5) The authentication account. FK cascade cleans auth identities/sessions.
  DELETE FROM auth.users WHERE id = _user_id;

  RETURN;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_account_data() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_account_data() FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_account_data() TO authenticated;

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.upsert_transaction(
  uuid, uuid, text, text, text, numeric, numeric, date, text
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_payment(
  uuid, uuid, numeric, text, uuid, text, text, text
) TO authenticated;