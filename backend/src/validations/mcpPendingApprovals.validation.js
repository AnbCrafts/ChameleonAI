import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const mcpApprovalFields = {
  id: commonFields.uuid,
  decision: z.enum(['approved', 'rejected']),
  decision_reason: z.string().trim().max(500).optional(),
};

export const decideMcpApprovalSchema = z.object({
  decision: mcpApprovalFields.decision,
  decision_reason: mcpApprovalFields.decision_reason,
});
