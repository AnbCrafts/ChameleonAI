import { z } from 'zod';
import { commonFields } from './common.validation.js';
import { userFields } from './users.validation.js';

export const tenantFields = {
  id: commonFields.uuid,
  name: z.string().trim().min(2).max(120),
  slug: commonFields.slug,
  tenancy_mode: z.enum(['shared_rls', 'dedicated_db']),
  db_name: z.string().regex(/^db_t_[a-z0-9]{16,32}$/).nullable(),
  status: z.enum(['trial', 'active', 'suspended', 'archived']),
  billing_email: userFields.email,
  legal_address: z.string().trim().max(500).optional(),
  tax_id: z.string().trim().max(64).optional(),
  monthly_spend_cap_cents: z.number().int().nonnegative().nullable(),
};

export const onboardTenantSchema = z.object({
  name: tenantFields.name,
  slug: tenantFields.slug,
  tenancy_mode: tenantFields.tenancy_mode.default('shared_rls'),
  billing_email: tenantFields.billing_email,
  owner_user_id: userFields.id,
  plan_id: commonFields.uuid,
});

export const suspendOrRestoreTenantSchema = z.object({
  reason: z.string().trim().min(3).max(500).optional(),
});

export const updateSpendCapSchema = z.object({
  monthly_spend_cap_cents: tenantFields.monthly_spend_cap_cents,
});
