-- ============================================================================
-- Dube backend: core functions + triggers
-- ============================================================================
-- Reconstructed on 2026-09-06 for project kablxxusmcqavttlcrqr (the canonical
-- Dube database). Source definitions were recovered from the previous
-- deployment (bicgrahnafrpedeniqbr) and are recreated here, with one addition:
-- handle_new_user now auto-creates a shop for shoppers (the app and the
-- integration tests rely on this).
--
-- Subsequent migrations:
--   20260906_dube_upsert_rpcs_and_notifications.sql
--   20260906_dube_rls_policies.sql
-- ============================================================================

-- ---------------------------------------------------------------------------
-- normalize_phone: canonical Ethiopian phone key ('2519...').
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.normalize_phone(p text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = public, pg_temp
AS $$
  select case
    when regexp_replace(coalesce(p, ''), '\D', '', 'g') ~ '^9[0-9]{8}$'
      then '251' || regexp_replace(coalesce(p, ''), '\D', '', 'g')
    when regexp_replace(coalesce(p, ''), '\D', '', 'g') ~ '^0[0-9]{9}$'
      then '251' || substr(regexp_replace(coalesce(p, ''), '\D', '', 'g'), 2)
    else regexp_replace(coalesce(p, ''), '\D', '', 'g')
  end;
$$;

-- ---------------------------------------------------------------------------
-- handle_new_user: mirror auth user meta into profiles on signup,
-- auto-create a shop for shoppers (one per owner), and adopt a phone's
-- orphan profile (migrated/legacy row whose auth user no longer exists) so
-- the signup keeps the old credit history instead of failing on the unique
-- phone constraint.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  meta JSONB := COALESCE(NEW.raw_user_meta_data, '{}'::jsonb);
  phone_val TEXT := NULLIF(COALESCE(meta->>'phone', ''), '');
  full_name_val TEXT := COALESCE(meta->>'full_name', '');
  role_val public.user_role := CASE
                                  WHEN meta->>'object_type' = 'shopper'
                                  THEN 'shopper'::public.user_role
                                  ELSE 'customer'::public.user_role
                                END;
  is_shopper_val BOOLEAN := COALESCE((meta->>'is_shopper')::boolean, false);
  existing_uuid uuid;
BEGIN
  SELECT id INTO existing_uuid
  FROM public.profiles
  WHERE id <> NEW.id
    AND phone = phone_val
    AND NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = public.profiles.id)
    AND NOT EXISTS (SELECT 1 FROM public.profiles p2 WHERE p2.id = NEW.id)
  LIMIT 1;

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

-- ---------------------------------------------------------------------------
-- prevent_unverified_phone_change: phone is the credit-history key.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_unverified_phone_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF new.phone IS DISTINCT FROM old.phone THEN
    IF current_user NOT IN ('postgres', 'service_role') THEN
      RAISE EXCEPTION 'phone number cannot be changed directly; it is linked to your credit history';
    END IF;
  END IF;
  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS prevent_unverified_phone_change ON public.profiles;
CREATE TRIGGER prevent_unverified_phone_change
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.prevent_unverified_phone_change();

-- ---------------------------------------------------------------------------
-- is_shop_owner: RLS helper (stable, security definer).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_shop_owner(shop_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  select exists (
    select 1 from public.shops s
    where s.id = shop_id and s.owner_id = auth.uid()
  );
$$;

-- ---------------------------------------------------------------------------
-- Customer-linking triggers (phone -> registered profile).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.link_transaction_customer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF new.customer_id IS NULL
     AND new.customer_phone IS NOT NULL
     AND new.customer_phone <> '' THEN
    SELECT id INTO new.customer_id
    FROM public.profiles
    WHERE public.normalize_phone(phone) = public.normalize_phone(new.customer_phone)
    LIMIT 1;
  END IF;
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_payment_customer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF new.customer_id IS NULL
     AND new.customer_phone IS NOT NULL
     AND new.customer_phone <> '' THEN
    SELECT id INTO new.customer_id
    FROM public.profiles
    WHERE public.normalize_phone(phone) = public.normalize_phone(new.customer_phone)
    LIMIT 1;
  END IF;
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_customer_profile()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF new.profile_id IS NULL AND new.phone IS NOT NULL AND new.phone <> '' THEN
    SELECT id INTO new.profile_id
    FROM public.profiles
    WHERE public.normalize_phone(phone) = public.normalize_phone(new.phone)
    LIMIT 1;
  END IF;
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_transactions_to_customer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  UPDATE public.transactions t
  SET customer_id = new.id
  WHERE t.customer_id IS NULL
    AND t.customer_phone IS NOT NULL
    AND t.customer_phone <> ''
    AND public.normalize_phone(t.customer_phone) = public.normalize_phone(new.phone);
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_payments_to_customer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  UPDATE public.payments p
  SET customer_id = new.id
  WHERE p.customer_id IS NULL
    AND p.customer_phone IS NOT NULL
    AND p.customer_phone <> ''
    AND public.normalize_phone(p.customer_phone) = public.normalize_phone(new.phone);
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_profiles_to_customers()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  UPDATE public.customers c
  SET profile_id = new.id
  WHERE c.profile_id IS NULL
    AND c.phone IS NOT NULL AND c.phone <> ''
    AND public.normalize_phone(c.phone) = public.normalize_phone(new.phone);
  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS link_transaction_customer ON public.transactions;
CREATE TRIGGER link_transaction_customer
  BEFORE INSERT ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.link_transaction_customer();

DROP TRIGGER IF EXISTS link_payment_customer ON public.payments;
CREATE TRIGGER link_payment_customer
  BEFORE INSERT ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.link_payment_customer();

DROP TRIGGER IF EXISTS link_customer_profile ON public.customers;
CREATE TRIGGER link_customer_profile
  BEFORE INSERT ON public.customers
  FOR EACH ROW EXECUTE FUNCTION public.link_customer_profile();

DROP TRIGGER IF EXISTS link_transactions_to_customer ON public.profiles;
CREATE TRIGGER link_transactions_to_customer
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.link_transactions_to_customer();

DROP TRIGGER IF EXISTS link_payments_to_customer ON public.profiles;
CREATE TRIGGER link_payments_to_customer
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.link_payments_to_customer();

DROP TRIGGER IF EXISTS link_profiles_to_customers ON public.profiles;
CREATE TRIGGER link_profiles_to_customers
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.link_profiles_to_customers();

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.normalize_phone(text)
  TO anon, authenticated, public;
GRANT EXECUTE ON FUNCTION public.is_shop_owner(uuid)
  TO anon, authenticated, public;