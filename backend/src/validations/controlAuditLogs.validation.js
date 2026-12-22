import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const controlAuditLogFields = {
  tenant_id: commonFields.uuid.optional(),
  action: z.string().trim().min(2).max(80).optional(),
  from: commonFields.isoDateTime.optional(),
  to: commonFields.isoDateTime.optional(),
};

export const listControlAuditQuerySchema = z.object({
  action: controlAuditLogFields.action,
  from: controlAuditLogFields.from,
  to: controlAuditLogFields.to,
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
