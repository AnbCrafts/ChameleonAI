import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const mcpToolExecutionFields = {
  tool_id: commonFields.uuid,
  status: z.enum(['success', 'error', 'timeout', 'pending_approval']),
};

export const listMcpExecutionsQuerySchema = z.object({
  tool_id: mcpToolExecutionFields.tool_id.optional(),
  status: mcpToolExecutionFields.status.optional(),
  limit: commonFields.limit,
});
