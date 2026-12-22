/**
 * Zod validation preHandler for Fastify routes.
 * Parses and replaces request.body, request.params, and/or request.query.
 */
export function validate(schemas = {}) {
  return async function zodValidationHook(request) {
    if (schemas.params) {
      request.params = schemas.params.parse(request.params);
    }
    if (schemas.query) {
      request.query = schemas.query.parse(request.query);
    }
    if (schemas.body) {
      request.body = schemas.body.parse(request.body);
    }
  };
}
