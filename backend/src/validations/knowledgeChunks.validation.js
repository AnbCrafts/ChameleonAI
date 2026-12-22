import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const knowledgeChunkFields = {
  id: commonFields.uuid,
  file_id: commonFields.uuid,
  query_text: z.string().trim().min(2).max(1000),
  top_k: z.number().int().min(1).max(20).default(5),
};

export const hybridSearchTestSchema = z.object({
  query_text: knowledgeChunkFields.query_text,
  top_k: knowledgeChunkFields.top_k,
  file_id: knowledgeChunkFields.file_id.optional(),
});
