/**
 * Wraps async Fastify route/controller handlers so all thrown errors
 * and rejected promises consistently flow to Fastify's centralized errorHandler.
 */
export function asyncHandler(fn) {
  return async function wrappedHandler(request, reply) {
    return await fn(request, reply);
  };
}
