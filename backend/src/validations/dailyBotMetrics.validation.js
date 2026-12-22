import { z } from 'zod';

export const dailyBotMetricFields = {
  from_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Expected YYYY-MM-DD date'),
  to_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Expected YYYY-MM-DD date'),
  channel: z.enum(['widget', 'hosted_url', 'api', 'mcp']),
};

export const botAnalyticsQuerySchema = z.object({
  from_date: dailyBotMetricFields.from_date.optional(),
  to_date: dailyBotMetricFields.to_date.optional(),
  channel: dailyBotMetricFields.channel.optional(),
});
