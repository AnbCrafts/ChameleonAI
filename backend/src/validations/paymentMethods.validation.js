import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const paymentMethodFields = {
  id: commonFields.uuid,
  provider: z.enum(['stripe', 'razorpay']),
  external_pm_id: z.string().trim().min(4).max(128),
  is_default: z.boolean().default(true),
};

export const addPaymentMethodSchema = z.object({
  provider: paymentMethodFields.provider.default('stripe'),
  external_pm_id: paymentMethodFields.external_pm_id,
  is_default: paymentMethodFields.is_default,
});
