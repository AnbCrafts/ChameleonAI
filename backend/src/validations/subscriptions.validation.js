import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const subscriptionFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  plan_id: commonFields.uuid,
  status: z.enum(['trialing', 'active', 'past_due', 'canceled']),
  billing_cycle: z.enum(['monthly', 'annual']),
  cancel_at_period_end: z.boolean(),
};

export const updateSubscriptionSchema = z.object({
  billing_cycle: subscriptionFields.billing_cycle.optional(),
  cancel_at_period_end: subscriptionFields.cancel_at_period_end.optional(),
});
