import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const chatbotFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  name: z.string().trim().min(2).max(100),
  slug: commonFields.slug,
  visibility_mode: z.enum(['public_widget', 'internal_rls', 'api_only']),
  allowed_origins: z.array(z.string().url('Each origin must be a valid URL')).max(25),
  custom_domain: z
    .string()
    .trim()
    .toLowerCase()
    .regex(/^[a-z0-9.-]+\.[a-z]{2,}$/, 'Must be a valid domain name')
    .nullable()
    .optional(),
  status: z.enum(['draft', 'provisioning', 'live', 'paused', 'archived']),
};

export const createChatbotSchema = z.object({
  name: chatbotFields.name,
  slug: chatbotFields.slug,
  visibility_mode: chatbotFields.visibility_mode.default('public_widget'),
  allowed_origins: chatbotFields.allowed_origins.default([]),
});

export const updateChatbotStatusSchema = z.object({
  status: z.enum(['live', 'paused', 'archived']),
});

export const updateChatbotDeploymentSchema = z.object({
  visibility_mode: chatbotFields.visibility_mode.optional(),
  allowed_origins: chatbotFields.allowed_origins.optional(),
  custom_domain: chatbotFields.custom_domain,
});
