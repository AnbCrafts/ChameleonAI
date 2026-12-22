import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const refreshTokenFields = {
  id: commonFields.uuid,
  user_id: commonFields.uuid,
  family_id: commonFields.uuid,
  refresh_token: z.string().min(20),
};

export const rotateRefreshTokenSchema = z.object({
  refresh_token: refreshTokenFields.refresh_token,
});
