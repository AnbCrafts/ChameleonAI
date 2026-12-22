import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const tenantMcpToolFields = {
  id: commonFields.uuid,
  bot_id: commonFields.uuid,
  name: z.string().trim().regex(/^[a-z][a-z0-9_]{1,62}$/, 'Tool name must be lowercase snake_case'),
  description: z.string().trim().min(5).max(500),
  endpoint_url: z.string().url('Must be a valid HTTP/HTTPS endpoint URL'),
  http_method: z.enum(['GET', 'POST', 'PUT']),
  input_schema_jsonb: z.record(z.string(), z.any()),
  timeout_ms: z.number().int().min(500).max(15000).default(3000),
  access_mode: z.enum(['read_only', 'requires_user_confirmation']).default('read_only'),
  requires_human_approval: z.boolean().default(false),
  is_enabled: z.boolean().default(true),
};

export const createMcpToolSchema = z.object({
  name: tenantMcpToolFields.name,
  description: tenantMcpToolFields.description,
  endpoint_url: tenantMcpToolFields.endpoint_url,
  http_method: tenantMcpToolFields.http_method.default('POST'),
  input_schema_jsonb: tenantMcpToolFields.input_schema_jsonb,
  headers: z.record(z.string(), z.string()).optional(),
  hmac_secret: z.string().min(16).optional(),
  timeout_ms: tenantMcpToolFields.timeout_ms,
  access_mode: tenantMcpToolFields.access_mode,
  requires_human_approval: tenantMcpToolFields.requires_human_approval,
});

export const updateMcpToolSchema = createMcpToolSchema.partial().extend({
  is_enabled: tenantMcpToolFields.is_enabled.optional(),
});

export const testMcpToolSchema = z.object({
  arguments: z.record(z.string(), z.any()).default({}),
});
