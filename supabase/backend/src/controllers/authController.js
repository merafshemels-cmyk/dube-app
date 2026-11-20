import { supabase, supabaseAdmin } from '../config/supabase.js';
import { requestOtp as sendOtp, verifyOtp as checkOtp } from '../services/otpService.js';
import ApiError from '../utils/ApiError.js';
import asyncHandler from '../utils/asyncHandler.js';
import logger from '../utils/logger.js';
import { phoneToEmail } from '../utils/phone.js';

const PHONE_AUTH_DISABLED =
  /phone (signups|logins) are disabled|signups with phone are disabled/i;

const PROFILE_COLUMNS =
  'id, phone, full_name, object_type, is_shopper, phone_verified, role_selected, created_at, updated_at';

const mapAuthError = (error) => {
  const message = (error?.message || '').toLowerCase();

  if (message.includes('already registered')) {
    return new ApiError(409, 'Account already registered', 'USER_EXISTS');
  }
  if (message.includes('invalid login credentials')) {
    return new ApiError(401, 'Invalid phone number or password', 'INVALID_CREDENTIALS');
  }
  if (
    message.includes('not confirmed') ||
    message.includes('should be confirmed')
  ) {
    return new ApiError(403, 'Account not verified yet', 'ACCOUNT_NOT_CONFIRMED');
  }
  if (message.includes('rate limit')) {
    return new ApiError(429, 'Too many attempts. Please wait and try again.', 'RATE_LIMITED');
  }
  if (message.includes('otp') && message.includes('expired')) {
    return new ApiError(400, 'OTP has expired. Please request a new one.', 'OTP_EXPIRED');
  }
  if (
    message.includes('otp') &&
    (message.includes('invalid') || message.includes('not found'))
  ) {
    return new ApiError(400, 'Invalid OTP code.', 'INVALID_OTP');
  }

  return new ApiError(500, error?.message || 'Authentication failed', 'AUTH_ERROR');
};

const getProfile = async (userId) => {
  const { data, error } = await supabaseAdmin
    .from('profiles')
    .select(PROFILE_COLUMNS)
    .eq('id', userId)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to load profile', 'PROFILE_LOAD_FAILED');
  }
  return data;
};

export const register = asyncHandler(async (req, res) => {
  const { phone, password, full_name } = req.validated.body;

  let auth = await supabase.auth.signUp({
    phone,
    password,
    options: {
      data: { full_name: full_name ?? null },
    },
  });

  // Fallback: until "Phone" is enabled in the Supabase dashboard,
  // register via a private derived email while keeping the real phone in the profile.
  if (auth.error && PHONE_AUTH_DISABLED.test(auth.error.message)) {
    logger.warn('Phone signup disabled, falling back to email auth');
    auth = await supabase.auth.signUp({
      email: phoneToEmail(phone),
      password,
      options: {
        data: { phone, full_name: full_name ?? null },
      },
    });
  }

  if (auth.error) {
    throw mapAuthError(auth.error);
  }

  const data = auth.data;
  logger.info('New user registered', { userId: data.user?.id, phone });

  const user = data.user
    ? { id: data.user.id, phone: data.user.phone ?? phone }
    : null;

  const profile = data.user ? await getProfile(data.user.id) : null;

  res.status(201).json({
    message: data.session
      ? 'Registration successful'
      : 'Account created. Please verify your phone number via OTP.',
    user,
    profile,
    session: data.session ?? null,
    requiresPhoneVerification: profile ? !profile.phone_verified : true,
  });
});

export const login = asyncHandler(async (req, res) => {
  const { phone, password } = req.validated.body;

  let auth = await supabase.auth.signInWithPassword({
    phone,
    password,
  });

  if (auth.error && PHONE_AUTH_DISABLED.test(auth.error.message)) {
    auth = await supabase.auth.signInWithPassword({
      email: phoneToEmail(phone),
      password,
    });
  }

  if (auth.error) {
    throw mapAuthError(auth.error);
  }

  const data = auth.data;
  const profile = await getProfile(data.user.id);

  logger.info('User logged in', { userId: data.user.id, phone });

  res.json({
    message: 'Login successful',
    user: { id: data.user.id, phone: data.user.phone ?? phone },
    profile,
    session: data.session,
    requiresPhoneVerification: profile ? !profile.phone_verified : true,
  });
});

export const requestOtp = asyncHandler(async (req, res) => {
  const { phone } = req.validated.body;

  const result = await sendOtp(phone);

  res.json(result);
});

export const verifyOtp = asyncHandler(async (req, res) => {
  const { phone, code } = req.validated.body;

  const result = await checkOtp(phone, code);

  res.json(result);
});

export const selectRole = asyncHandler(async (req, res) => {
  const { role } = req.validated.body;
  const isShopper = role === 'shopper';

  const { data: profile, error: updateError } = await supabaseAdmin
    .from('profiles')
    .update({
      object_type: role,
      is_shopper: isShopper,
      role_selected: true,
    })
    .eq('id', req.user.id)
    .select(PROFILE_COLUMNS)
    .maybeSingle();

  if (updateError) {
    throw new ApiError(500, 'Failed to save role', 'ROLE_SAVE_FAILED');
  }
  if (!profile) {
    throw new ApiError(404, 'Profile not found', 'PROFILE_NOT_FOUND');
  }

  if (!profile.phone_verified) {
    throw new ApiError(
      403,
      'Verify your phone number before selecting a role.',
      'ROLE_BEFORE_VERIFICATION'
    );
  }

  const { error: metadataError } = await supabaseAdmin.auth.admin.updateUserById(
    req.user.id,
    {
      user_metadata: {
        full_name: profile.full_name,
        object_type: role,
        is_shopper: isShopper,
        role_selected: true,
      },
    }
  );

  if (metadataError) {
    logger.warn('Failed to sync role metadata to Auth', {
      userId: req.user.id,
      message: metadataError.message,
    });
  }

  logger.info('Role selected', { userId: req.user.id, role });

  res.json({
    message: 'Role saved successfully',
    profile,
  });
});

export const me = asyncHandler(async (req, res) => {
  const profile = await getProfile(req.user.id);

  if (!profile) {
    throw new ApiError(404, 'Profile not found', 'PROFILE_NOT_FOUND');
  }

  res.json({
    user: req.user,
    profile,
  });
});

export const updateProfile = asyncHandler(async (req, res) => {
  const updates = req.validated.body;

  const { data: profile, error } = await supabaseAdmin
    .from('profiles')
    .update(updates)
    .eq('id', req.user.id)
    .select(PROFILE_COLUMNS)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to update profile', 'PROFILE_UPDATE_FAILED');
  }
  if (!profile) {
    throw new ApiError(404, 'Profile not found', 'PROFILE_NOT_FOUND');
  }

  res.json({
    message: 'Profile updated',
    profile,
  });
});
