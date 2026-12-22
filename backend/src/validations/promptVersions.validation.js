import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const promptVersionFields = {
  id: commonFields.uuid,
  bot_id: commonFields.uuid,
  system_prompt: z.string().trim().min(10, 'System prompt must be at least 10 characters').max(12000),
  variables_jsonb: z.record(z.string(), z.string()).default({}),
  guardrails_jsonb: z.object({
    strict_grounding: z.boolean().default(true),
    pii_redaction: z.boolean().default(false),
    fallback_message: z.string().trim().max(500).optional(),
    forbidden_topics: z.array(z.string().trim().max(80)).max(50).default([]),
  }),
  change_summary: z.string().trim().max(250).optional(),
};

export const publishPromptSchema = z.object({
  system_prompt: promptVersionFields.system_prompt,
  variables_jsonb: promptVersionFields.variables_jsonb.optional(),
  guardrails_jsonb: promptVersionFields.guardrails_jsonb.optional(),
  change_summary: promptVersionFields.change_summary,
});

export const rollbackPromptParamsSchema = z.object({
  botId: promptVersionFields.bot_id,
  versionId: promptVersionFields.id,
});
