import { supabaseAdmin } from '../config/supabase.js';
import ApiError from '../utils/ApiError.js';
import asyncHandler from '../utils/asyncHandler.js';

const CUSTOMER_COLUMNS =
  'id, user_id, name, phone, idempotency_key, created_at, updated_at';

const toOwnerError = () =>
  new ApiError(404, 'Customer not found', 'CUSTOMER_NOT_FOUND');

const getHeaderIdempotencyKey = (req) => {
  const key = req.headers['idempotency-key'];
  if (typeof key === 'string' && key.length >= 8 && key.length <= 128) {
    return key;
  }
  return null;
};

const findByIdempotencyKey = async (idempotencyKey, userId) => {
  const { data: customer, error } = await supabaseAdmin
    .from('customers')
    .select(CUSTOMER_COLUMNS)
    .eq('idempotency_key', idempotencyKey)
    .eq('user_id', userId)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to check existing customer', 'CUSTOMER_CHECK_FAILED');
  }
  return customer;
};

export const listCustomers = asyncHandler(async (req, res) => {
  const limit = Math.min(Number(req.query.limit) || 100, 500);
  const offset = Math.max(Number(req.query.offset) || 0, 0);

  const { data: customers, error, count } = await supabaseAdmin
    .from('customers')
    .select(CUSTOMER_COLUMNS, { count: 'exact' })
    .eq('user_id', req.user.id)
    .order('created_at', { ascending: false })
    .range(offset, offset + limit - 1);

  if (error) {
    throw new ApiError(500, 'Failed to list customers', 'CUSTOMERS_FETCH_FAILED');
  }

  res.json({
    data: customers,
    meta: {
      limit,
      offset,
      total: count ?? customers.length,
    },
  });
});

export const getCustomer = asyncHandler(async (req, res) => {
  const { id } = req.validated.params;

  const { data: customer, error } = await supabaseAdmin
    .from('customers')
    .select(CUSTOMER_COLUMNS)
    .eq('id', id)
    .eq('user_id', req.user.id)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to fetch customer', 'CUSTOMERS_FETCH_FAILED');
  }
  if (!customer) {
    throw toOwnerError();
  }

  res.json(customer);
});

export const createCustomer = asyncHandler(async (req, res) => {
  const { name, phone } = req.validated.body;
  const idempotencyKey = getHeaderIdempotencyKey(req);

  if (idempotencyKey) {
    const existing = await findByIdempotencyKey(idempotencyKey, req.user.id);
    if (existing) {
      return res.json(existing);
    }
  }

  const { data: customer, error } = await supabaseAdmin
    .from('customers')
    .insert({
      user_id: req.user.id,
      name,
      phone: phone ?? null,
      idempotency_key: idempotencyKey ?? null,
    })
    .select(CUSTOMER_COLUMNS)
    .single();

  if (error) {
    if (idempotencyKey && /duplicate/i.test(error.message)) {
      const existing = await findByIdempotencyKey(idempotencyKey, req.user.id);
      if (existing) {
        return res.json(existing);
      }
    }
    throw new ApiError(500, 'Failed to create customer', 'CUSTOMER_CREATE_FAILED');
  }

  res.status(201).json(customer);
});

export const updateCustomer = asyncHandler(async (req, res) => {
  const { id } = req.validated.params;
  const updates = req.validated.body;

  if (Object.keys(updates).length === 0) {
    throw new ApiError(400, 'Nothing to update', 'EMPTY_UPDATE');
  }

  const { data: customer, error } = await supabaseAdmin
    .from('customers')
    .update(updates)
    .eq('id', id)
    .eq('user_id', req.user.id)
    .select(CUSTOMER_COLUMNS)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to update customer', 'CUSTOMER_UPDATE_FAILED');
  }
  if (!customer) {
    throw toOwnerError();
  }

  res.json(customer);
});

export const deleteCustomer = asyncHandler(async (req, res) => {
  const { id } = req.validated.params;

  const { data: deleted, error } = await supabaseAdmin
    .from('customers')
    .delete({ count: 'exact' })
    .eq('id', id)
    .eq('user_id', req.user.id);

  if (error) {
    throw new ApiError(500, 'Failed to delete customer', 'CUSTOMER_DELETE_FAILED');
  }
  if (!deleted || deleted.length === 0) {
    throw toOwnerError();
  }

  res.json({ message: 'Customer deleted' });
});
