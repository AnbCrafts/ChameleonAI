import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const auditLogFields = {
  tenant_id: commonFields.uuid,
  from: commonFields.isoDateTime.optional(),
  to: commonFields.isoDateTime.optional(),
};

export const verifyAuditChainSchema = z.object({
  from: auditLogFields.from,
  to: auditLogFields.to,
});
