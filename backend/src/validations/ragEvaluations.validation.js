import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const ragEvaluationFields = {
  message_id: commonFields.uuid,
  user_rating: z.union([z.literal(-1), z.literal(1)]),
  feedback_comment: z.string().trim().max(500).optional(),
};

export const submitFeedbackSchema = z.object({
  user_rating: ragEvaluationFields.user_rating,
  feedback_comment: ragEvaluationFields.feedback_comment,
});
