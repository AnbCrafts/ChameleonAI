import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const apiKeyFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  bot_id: commonFields.uuid.nullable().optional(),
  name: z.string().trim().min(2).max(80),
  key_type: z.enum(['backend_rw', 'chat_public', 'mcp_readonly']),
  scopes: z.array(z.string().min(1)).min(1),
  expires_at: commonFields.isoDateTime.optional(),
};

export const createApiKeySchema = z.object({
  name: apiKeyFields.name,
  key_type: apiKeyFields.key_type,
  bot_id: apiKeyFields.bot_id,
  scopes: apiKeyFields.scopes,
  expires_at: apiKeyFields.expires_at,
});
