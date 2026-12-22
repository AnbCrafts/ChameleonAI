import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const userFields = {
  id: commonFields.uuid,
  email: z.string().trim().toLowerCase().email('Invalid email address').max(254),
  full_name: z.string().trim().min(2, 'Name must be at least 2 characters').max(120),
  password: z
    .string()
    .min(8, 'Password must be at least 8 characters')
    .max(128, 'Password cannot exceed 128 characters'),
  is_super_admin: z.boolean(),
  mfa_enabled: z.boolean(),
  totp_code: z.string().trim().regex(/^\d{6}$/, 'MFA code must be a 6-digit number'),
  status: z.enum(['active', 'locked', 'disabled']),
};

export const registerUserSchema = z.object({
  email: userFields.email,
  full_name: userFields.full_name,
  password: userFields.password,
  organization_name: z.string().trim().min(2).max(120).optional(),
  organization_slug: commonFields.slug.optional(),
});

export const loginUserSchema = z.object({
  email: userFields.email,
  password: userFields.password,
});

export const verifyMfaSchema = z.object({
  mfa_token: z.string().min(10),
  code: userFields.totp_code,
});

export const updateUserStatusSchema = z.object({
  status: userFields.status,
});
