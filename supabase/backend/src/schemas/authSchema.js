import { z } from 'zod';

const phoneSchema = z
  .string()
  .min(7, 'Phone number is too short')
  .max(20, 'Phone number is too long')
  .regex(/^\+?[0-9\s-]+$/, 'Phone number must be a valid format');

export const registerSchema = z.object({
  body: z
    .object({
      phone: phoneSchema,
      password: z
        .string()
        .min(4, 'Password must be at least 4 characters')
        .max(72, 'Password must be at most 72 characters'),
      full_name: z.string().trim().min(1, 'Full name is required').max(100).optional(),
    })
    .strict(),
});

export const loginSchema = z.object({
  body: z
    .object({
      phone: phoneSchema,
      password: z.string().min(1, 'Password is required'),
    })
    .strict(),
});

export const requestOtpSchema = z.object({
  body: z
    .object({
      phone: phoneSchema,
    })
    .strict(),
});

export const verifyOtpSchema = z.object({
  body: z
    .object({
      phone: phoneSchema,
      code: z
        .string()
        .regex(/^\d{6}$/, 'OTP code must be exactly 6 digits'),
    })
    .strict(),
});

export const selectRoleSchema = z.object({
  body: z
    .object({
      role: z.enum(['customer', 'shopper']),
    })
    .strict(),
});

export const updateProfileSchema = z.object({
  body: z
    .object({
      full_name: z.string().trim().min(1).max(100).optional(),
    })
    .strict(),
});
