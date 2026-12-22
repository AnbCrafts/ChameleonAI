import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const tenantMembershipFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  user_id: commonFields.uuid,
  role: z.enum([
    'tenant_owner',
    'tenant_admin',
    'tenant_billing',
    'tenant_developer',
    'tenant_editor',
    'tenant_viewer',
  ]),
};

export const updateMemberRoleSchema = z.object({
  role: tenantMembershipFields.role,
});
