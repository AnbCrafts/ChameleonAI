import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const paymentTransactionFields = {
  id: commonFields.uuid,
  invoice_id: commonFields.uuid,
  amount_cents: z.number().int().nonnegative(),
  currency: z.string().length(3).toUpperCase().default('USD'),
  status: z.enum(['pending', 'succeeded', 'failed', 'refunded']),
  gateway_tx_id: z.string().min(3),
};

export const listPaymentTxQuerySchema = z.object({
  invoice_id: paymentTransactionFields.invoice_id.optional(),
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
