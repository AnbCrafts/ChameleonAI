import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const spendLedgerFields = {
  id: z.coerce.number().int().positive(),
  bot_id: commonFields.uuid.nullable().optional(),
  entry_type: z.enum(['base_fee', 'token_overage', 'storage_overage', 'credit_grant', 'invoice_settlement']),
};

export const listSpendLedgerQuerySchema = z.object({
  bot_id: commonFields.uuid.optional(),
  entry_type: spendLedgerFields.entry_type.optional(),
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
