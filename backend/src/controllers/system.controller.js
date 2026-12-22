import { controlPool } from '../db/pools.db.js';
import { asyncHandler } from '../utils/asyncHandler.utils.js';
import { sendSuccess } from '../utils/apiResponse.utils.js';
import { getJwks } from '../utils/jwt.utils.js';

/**
 * GET /health
 * Liveness and database readiness probe.
 */
export const healthCheck = asyncHandler(async (request, reply) => {
  let dbStatus = 'up';
  try {
    await controlPool.query('SELECT 1');
  } catch {
    dbStatus = 'unreachable';
  }

  return sendSuccess(reply, {
    message: dbStatus === 'up' ? 'Service healthy' : 'Service degraded (database unreachable)',
    data: {
      status: dbStatus === 'up' ? 'ok' : 'degraded',
      service: 'chameleonai-backend',
      environment: process.env.NODE_ENV ?? 'development',
      database: dbStatus,
      uptimeSeconds: Math.round(process.uptime()),
      timestamp: new Date().toISOString(),
    },
  });
});

/**
 * GET /v1/bots/:slug/ping
 * Verifies tenant/bot slug resolution.
 */
export const botPing = asyncHandler(async (request, reply) => {
  const { slug } = request.params;
  return sendSuccess(reply, {
    message: `ChameleonAI gateway is ready for bot '${slug}'.`,
    data: { botSlug: slug },
  });
});

/**
 * GET /.well-known/jwks.json
 * Standard JWKS endpoint exposing public RS256 keys for stateless JWT verification.
 */
export const getJwksEndpoint = asyncHandler(async (_request, reply) => {
  const jwks = await getJwks();
  return reply.code(200).send(jwks);
});
