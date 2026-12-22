import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const tenantDbMigrationFields = {
  tenant_id: commonFields.uuid,
  target_version: z.number().int().positive(),
  status: z.enum(['pending', 'running', 'succeeded', 'failed']),
};

export const runRollingMigrationSchema = z.object({
  target_version: tenantDbMigrationFields.target_version,
  batch_size: z.number().int().min(1).max(50).default(10),
});
