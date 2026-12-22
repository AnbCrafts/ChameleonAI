import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const outboxEventFields = {
  id: commonFields.uuid,
  status: z.enum(['pending', 'published', 'failed']),
  batch_size: z.coerce.number().int().min(1).max(200).default(50),
};

export const listOutboxQuerySchema = z.object({
  status: outboxEventFields.status.optional(),
  limit: commonFields.limit,
});
