import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const planHistoryFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  subscription_id: commonFields.uuid,
  from_plan_id: commonFields.uuid.nullable(),
  to_plan_id: commonFields.uuid,
  reason: z.string().trim().max(500).optional(),
};

export const listPlanHistoryQuerySchema = z.object({
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
