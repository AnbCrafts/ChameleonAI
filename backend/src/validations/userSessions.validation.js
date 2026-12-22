import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const userSessionFields = {
  id: commonFields.uuid,
  user_id: commonFields.uuid,
  tenant_id: commonFields.uuid.nullable(),
  device_label: z.string().trim().max(120).optional(),
};

export const revokeSessionParamsSchema = z.object({
  sessionId: userSessionFields.id,
});
