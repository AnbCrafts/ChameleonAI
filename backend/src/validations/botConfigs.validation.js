import { z } from 'zod';
import { commonFields } from './common.validation.js';

const hexColor = z.string().regex(/^#[0-9a-fA-F]{6}$/, 'Must be a 6-digit hex color');

export const botConfigFields = {
  bot_id: commonFields.uuid,
  company_profile_jsonb: z.object({
    name: z.string().trim().min(1).max(120),
    industry: z.string().trim().max(80).optional(),
    support_email: z.string().email().optional(),
    support_url: z.string().url().optional(),
    voice: z.enum(['Formal', 'Friendly', 'Technical', 'Concise']).default('Friendly'),
  }),
  theme_jsonb: z.object({
    primaryColor: hexColor.default('#2563EB'),
    secondaryColor: hexColor.optional(),
    headerBg: hexColor.optional(),
    userBubbleColor: hexColor.optional(),
    botBubbleColor: hexColor.optional(),
    fontFamily: z.string().trim().min(1).max(60).default('Inter'),
    borderRadius: z.enum(['sharp', 'rounded', 'pill']).default('rounded'),
    position: z.enum(['bottom-right', 'bottom-left']).default('bottom-right'),
    mode: z.enum(['light', 'dark', 'system']).default('light'),
    headerTitle: z.string().trim().max(60).optional(),
    welcomeMessage: z.string().trim().max(300).optional(),
  }),
  formatting_logic_jsonb: z.object({
    outputStyle: z.enum(['rich_markdown', 'structured_cards', 'concise_bullets', 'executive_summary']).default('rich_markdown'),
    maxWords: z.number().int().min(50).max(1500).default(300),
    showCitations: z.boolean().default(true),
    starterQuestions: z.array(z.string().trim().max(120)).max(4).default([]),
    showFeedbackButtons: z.boolean().default(true),
  }),
  llm_provider: z.enum(['openai', 'gemini', 'anthropic', 'ollama']),
  llm_model: z.string().trim().min(1).max(80),
};

export const updateBotDesignSchema = z.object({
  company_profile_jsonb: botConfigFields.company_profile_jsonb.optional(),
  theme_jsonb: botConfigFields.theme_jsonb,
  formatting_logic_jsonb: botConfigFields.formatting_logic_jsonb,
});
