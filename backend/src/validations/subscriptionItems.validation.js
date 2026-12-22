import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const subscriptionItemFields = {
  id: commonFields.uuid,
  subscription_id: commonFields.uuid,
  bot_id: commonFields.uuid.nullable().optional(),
  item_type: z.enum(['bot_license', 'dedicated_db_addon', 'extra_storage']),
  unit_price_cents: z.number().int().nonnegative(),
  quantity: z.number().int().positive(),
  auto_renew: z.boolean(),
};

export const toggleSubscriptionItemSchema = z.object({
  auto_renew: subscriptionItemFields.auto_renew,
});
