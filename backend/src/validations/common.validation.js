import { z } from 'zod';

export const commonFields = {
  uuid: z.string().uuid('Must be a valid UUID'),
  slug: z
    .string()
    .trim()
    .toLowerCase()
    .regex(/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/, 'Slug must be 3-63 lowercase alphanumeric characters or hyphens'),
  cursor: z.string().min(1).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(25),
  isoDateTime: z.string().datetime(),
  ipAddress: z.string().min(3).max(64),
};

export const cursorPaginationSchema = z.object({
  cursor: commonFields.cursor,
  limit: commonFields.limit,
});
