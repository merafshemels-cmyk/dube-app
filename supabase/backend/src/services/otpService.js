import crypto from 'node:crypto';
import { supabaseAdmin } from '../config/supabase.js';
import ApiError from '../utils/ApiError.js';
import logger from '../utils/logger.js';
import { normalizePhone, maskPhone } from '../utils/phone.js';
import { sendOtpMessage } from './telegramBot.js';

const OTP_LENGTH = 6;
const OTP_TTL_SECONDS = 5 * 60;
const OTP_MAX_ATTEMPTS = 5;
const OTP_SEND_COOLDOWN_MS = 60 * 1000;

const PROFILE_COLUMNS =
  'id, phone, full_name, object_type, is_shopper, phone_verified, role_selected, created_at, updated_at';

const hashCode = (code) =>
  crypto.createHash('sha256').update(code).digest('hex');

const generateCode = () =>
  crypto
    .randomInt(0, 10 ** OTP_LENGTH)
    .toString()
    .padStart(OTP_LENGTH, '0');

export const requestOtp = async (phone) => {
  const normalized = normalizePhone(phone);

  const { data: existing, error: fetchError } = await supabaseAdmin
    .from('otp_verifications')
    .select('created_at')
    .eq('phone', normalized)
    .maybeSingle();

  if (fetchError) {
    throw new ApiError(500, 'Failed to prepare OTP', 'OTP_PREPARE_FAILED');
  }

  if (existing) {
    const elapsed = Date.now() - new Date(existing.created_at).getTime();
    if (elapsed < OTP_SEND_COOLDOWN_MS) {
      throw new ApiError(429, 'Please wait before requesting a new OTP.', 'OTP_COOLDOWN');
    }
  }

  const code = generateCode();
  const expiresAt = new Date(Date.now() + OTP_TTL_SECONDS * 1000).toISOString();

  const { error: upsertError } = await supabaseAdmin.from('otp_verifications').upsert(
    {
      phone: normalized,
      code_hash: hashCode(code),
      attempts: 0,
      verified: false,
      expires_at: expiresAt,
      created_at: new Date().toISOString(),
    },
    { onConflict: 'phone' }
  );

  if (upsertError) {
    throw new ApiError(500, 'Failed to store OTP', 'OTP_STORE_FAILED');
  }

  try {
    await sendOtpMessage(normalized, code);
  } catch (err) {
    await supabaseAdmin.from('otp_verifications').delete().eq('phone', normalized);
    throw err;
  }

  logger.info('OTP sent', { phone: maskPhone(normalized) });
  return { message: 'OTP sent via Telegram', phoneMasked: maskPhone(normalized) };
};

export const verifyOtp = async (phone, code) => {
  const normalized = normalizePhone(phone);

  const { data: record, error: fetchError } = await supabaseAdmin
    .from('otp_verifications')
    .select('code_hash, attempts, expires_at, verified')
    .eq('phone', normalized)
    .maybeSingle();

  if (fetchError) {
    throw new ApiError(500, 'Failed to verify OTP', 'OTP_VERIFY_FAILED');
  }
  if (!record) {
    throw new ApiError(400, 'No OTP was requested for this phone number.', 'INVALID_OTP');
  }

  if (Date.now() > new Date(record.expires_at).getTime()) {
    await supabaseAdmin.from('otp_verifications').delete().eq('phone', normalized);
    throw new ApiError(400, 'OTP has expired. Please request a new one.', 'OTP_EXPIRED');
  }

  if (record.verified) {
    throw new ApiError(400, 'OTP has already been used. Request a new one.', 'OTP_ALREADY_USED');
  }

  const codeValid = hashCode(String(code)) === record.code_hash;

  if (!codeValid) {
    const attempts = record.attempts + 1;
    if (attempts >= OTP_MAX_ATTEMPTS) {
      await supabaseAdmin.from('otp_verifications').delete().eq('phone', normalized);
      throw new ApiError(429, 'Too many incorrect attempts. Request a new OTP.', 'OTP_ATTEMPTS_EXCEEDED');
    }
    await supabaseAdmin.from('otp_verifications').update({ attempts }).eq('phone', normalized);
    throw new ApiError(400, 'Invalid OTP code.', 'INVALID_OTP');
  }

  await supabaseAdmin
    .from('otp_verifications')
    .update({ verified: true })
    .eq('phone', normalized);

  const { data: profile } = await supabaseAdmin
    .from('profiles')
    .select('id')
    .eq('phone', normalized)
    .maybeSingle();

  let verifiedUser = null;

  if (profile) {
    const { error: confirmError } = await supabaseAdmin.auth.admin.updateUserById(profile.id, {
      phone_confirm: true,
    });
    if (confirmError) {
      logger.warn('Failed to confirm phone in Supabase Auth', {
        userId: profile.id,
        message: confirmError.message,
      });
    }

    const { data: updated, error: updateError } = await supabaseAdmin
      .from('profiles')
      .update({ phone_verified: true })
      .eq('id', profile.id)
      .select(PROFILE_COLUMNS)
      .maybeSingle();

    if (updateError) {
      throw new ApiError(500, 'Failed to mark phone as verified', 'PHONE_VERIFY_UPDATE_FAILED');
    }
    verifiedUser = updated;
  }

  logger.info('Phone verified', { phone: maskPhone(normalized) });
  return {
    message: 'Phone number verified successfully.',
    verified: true,
    user: verifiedUser,
  };
};
