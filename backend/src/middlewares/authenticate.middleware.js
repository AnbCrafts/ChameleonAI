import { ApiError } from '../utils/apiError.utils.js';
import { verifyAccessToken } from '../utils/jwt.utils.js';

/**
 * Verifies RS256 Bearer JWT and attaches normalized user claims to request.user.
 */
export async function authenticate(request) {
  const authHeader = request.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw ApiError.unauthorized('Missing or invalid Authorization header.');
  }

  const token = authHeader.slice(7).trim();
  if (!token) {
    throw ApiError.unauthorized('Bearer token is empty.');
  }

  try {
    const payload = await verifyAccessToken(token);
    request.user = {
      id: payload.sub,
      email: payload.email ?? null,
      isSuperAdmin: Boolean(payload.is_super_admin),
      tenantId: payload.tenant_id ?? null,
      role: payload.role ?? null,
      jti: payload.jti ?? null,
    };
  } catch {
    throw ApiError.unauthorized('Access token is invalid or expired.');
  }
}
