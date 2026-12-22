import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const chatMessageFields = {
  id: commonFields.uuid,
  session_id: commonFields.uuid,
  content: z.string().trim().min(1, 'Message cannot be empty').max(4000),
};

export const streamChatMessageSchema = z.object({
  session_id: chatMessageFields.session_id,
  message: chatMessageFields.content,
});
