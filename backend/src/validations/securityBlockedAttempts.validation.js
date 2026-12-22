import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const securityBlockedAttemptFields = {
  id: z.coerce.number().int().positive(),
  tenant_id: commonFields.uuid.nullable(),
  bot_id: commonFields.uuid.nullable(),
  attempt_type: z.enum(['invalid_origin', 'invalid_widget_key', 'rate_limit', 'invalid_jwt']),
  origin: z.string().max(255).optional(),
  ip_address: commonFields.ipAddress,
};

export const listBlockedAttemptsQuerySchema = z.object({
  attempt_type: securityBlockedAttemptFields.attempt_type.optional(),
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
