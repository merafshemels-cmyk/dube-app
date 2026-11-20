import { z } from 'zod';

const idSchema = z.string().uuid('Invalid customer id');

export const createCustomerSchema = z.object({
  body: z
    .object({
      name: z.string().trim().min(1, 'Name is required').max(100),
      phone: z
        .string()
        .max(20)
        .regex(/^\+?[0-9\s-]*$/, 'Phone number must be a valid format')
        .optional()
        .nullable(),
    })
    .strict(),
});

export const updateCustomerSchema = z.object({
  params: z.object({
    id: idSchema,
  }),
  body: z
    .object({
      name: z.string().trim().min(1, 'Name is required').max(100).optional(),
      phone: z
        .string()
        .max(20)
        .regex(/^\+?[0-9\s-]*$/, 'Phone number must be a valid format')
        .optional()
        .nullable(),
    })
    .strict(),
});

export const customerIdParamSchema = z.object({
  params: z.object({
    id: idSchema,
  }),
});
