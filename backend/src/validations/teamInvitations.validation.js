import { z } from 'zod';
import { commonFields } from './common.validation.js';
import { userFields } from './users.validation.js';
import { tenantMembershipFields } from './tenantMemberships.validation.js';

export const teamInvitationFields = {
  id: commonFields.uuid,
  tenant_id: commonFields.uuid,
  email: userFields.email,
  role: tenantMembershipFields.role,
  token: z.string().min(16),
  status: z.enum(['pending', 'accepted', 'revoked', 'expired']),
};

export const createTeamInviteSchema = z.object({
  email: teamInvitationFields.email,
  role: teamInvitationFields.role,
});

export const acceptTeamInviteSchema = z.object({
  token: teamInvitationFields.token,
});
