import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const invoiceFields = {
  id: commonFields.uuid,
  status: z.enum(['draft', 'open', 'paid', 'past_due', 'failed', 'refunded']),
};

export const listInvoicesQuerySchema = z.object({
  status: invoiceFields.status.optional(),
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
