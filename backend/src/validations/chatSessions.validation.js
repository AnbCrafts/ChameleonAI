import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const chatSessionFields = {
  id: commonFields.uuid,
  channel: z.enum(['widget', 'hosted_url', 'api', 'mcp']),
  end_user_ref: z.string().trim().max(120).optional(),
  visibility_scope: z.enum(['public', 'internal_only']).default('public'),
};

export const createChatSessionSchema = z.object({
  session_id: chatSessionFields.id.optional(),
  channel: chatSessionFields.channel.default('widget'),
  end_user_ref: chatSessionFields.end_user_ref,
});
