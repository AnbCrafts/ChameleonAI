import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const planFields = {
  id: commonFields.uuid,
  code: z.string().trim().toLowerCase().regex(/^[a-z0-9_-]{2,40}$/),
  name: z.string().trim().min(2).max(80),
  monthly_base_cents: z.number().int().nonnegative(),
  included_bots: z.number().int().nonnegative(),
  included_tokens_monthly: z.number().int().nonnegative(),
  included_storage_mb: z.number().int().nonnegative(),
  overage_per_1m_tokens_cents: z.number().int().nonnegative(),
  dedicated_db_addon_cents: z.number().int().nonnegative(),
  features_jsonb: z.record(z.string(), z.any()).default({}),
  is_public: z.boolean().default(true),
  is_active: z.boolean().default(true),
};

export const createPlanSchema = z.object({
  code: planFields.code,
  name: planFields.name,
  monthly_base_cents: planFields.monthly_base_cents,
  included_bots: planFields.included_bots,
  included_tokens_monthly: planFields.included_tokens_monthly,
  included_storage_mb: planFields.included_storage_mb,
  overage_per_1m_tokens_cents: planFields.overage_per_1m_tokens_cents,
  dedicated_db_addon_cents: planFields.dedicated_db_addon_cents,
  features_jsonb: planFields.features_jsonb,
  is_public: planFields.is_public,
  is_active: planFields.is_active,
});

export const updatePlanSchema = createPlanSchema.partial();
