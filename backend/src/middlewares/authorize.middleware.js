import { ApiError } from '../utils/apiError.utils.js';

/**
 * Restricts route access to Platform Super-Admins only.
 */
export async function requireSuperAdmin(request) {
  if (!request.user) {
    throw ApiError.unauthorized('Authentication required.');
  }
  if (!request.user.isSuperAdmin) {
    throw ApiError.forbidden('Super-Admin privileges required.');
  }
}

/**
 * Restricts route access to authenticated Tenant members with one of the allowed RBAC roles.
 */
export function requireTenantRoles(...allowedRoles) {
  return async function tenantRoleGuard(request) {
    if (!request.user) {
      throw ApiError.unauthorized('Authentication required.');
    }

    if (!request.user.tenantId) {
      throw ApiError.forbidden('Active tenant context is required.');
    }

    if (allowedRoles.length > 0 && !allowedRoles.includes(request.user.role)) {
      throw ApiError.forbidden(
        `Role '${request.user.role ?? 'none'}' is not permitted to perform this action.`
      );
    }
  };
}

/**
 * Prevents cross-tenant tampering when a route or payload includes an explicit tenantId.
 */
export function assertTenantMatch(request, targetTenantId) {
  if (targetTenantId && request.user?.tenantId && targetTenantId !== request.user.tenantId) {
    throw ApiError.forbidden('Cross-tenant resource access is forbidden.');
  }
}
