import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const processedEventFields = {
  event_id: commonFields.uuid,
  consumer_name: z.string().trim().min(2).max(100),
};

export const checkProcessedEventSchema = z.object({
  event_id: processedEventFields.event_id,
  consumer_name: processedEventFields.consumer_name,
});
