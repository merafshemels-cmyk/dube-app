import { z } from 'zod';

const phoneNumberSchema = z
  .string()
  .min(7, 'Phone number is too short')
  .max(20, 'Phone number is too long')
  .regex(/^\+?[0-9\s-]+$/, 'Phone number must be a valid format');

export const sendOtpSchema = z.object({
  body: z
    .object({
      phone_number: phoneNumberSchema,
    })
    .strict(),
});

export const verifyOtpSchema = z.object({
  body: z
    .object({
      phone_number: phoneNumberSchema,
      otp_code: z
        .string()
        .regex(/^\d{6}$/, 'OTP code must be exactly 6 digits'),
    })
    .strict(),
});
