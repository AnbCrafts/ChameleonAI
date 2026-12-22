import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const tenantRequestFields = {
  id: commonFields.uuid,
  bot_id: commonFields.uuid.nullable().optional(),
  requested_plan_id: commonFields.uuid.nullable().optional(),
  request_type: z.enum([
    'plan_subscription',
    'plan_change',
    'dedicated_db_upgrade',
    'quota_increase',
    'custom_domain_ssl',
    'data_export',
    'support_ticket',
  ]),
  status: z.enum(['queued', 'under_review', 'approved', 'provisioning', 'completed', 'rejected']),
  payload_jsonb: z.record(z.string(), z.any()).default({}),
  reviewer_notes: z.string().trim().max(1000).optional(),
};

export const createPlanRequestSchema = z.object({
  requested_plan_id: commonFields.uuid,
  request_type: z.enum(['plan_subscription', 'plan_change']).default('plan_change'),
  payload_jsonb: tenantRequestFields.payload_jsonb,
});

export const createTenantRequestSchema = z.object({
  bot_id: tenantRequestFields.bot_id,
  request_type: z.enum([
    'dedicated_db_upgrade',
    'quota_increase',
    'custom_domain_ssl',
    'data_export',
    'support_ticket',
  ]),
  payload_jsonb: tenantRequestFields.payload_jsonb,
});

export const reviewTenantRequestSchema = z.object({
  decision: z.enum(['approved', 'rejected']),
  reviewer_notes: tenantRequestFields.reviewer_notes,
});
