import { ZodError } from 'zod';
import { ApiError } from '../utils/apiError.utils.js';

const PG_ERROR_MAP = {
  '23505': { status: 409, code: 'CONFLICT', message: 'Resource already exists (unique constraint violation).' },
  '23503': { status: 400, code: 'INVALID_REFERENCE', message: 'Referenced resource does not exist.' },
  '23514': { status: 400, code: 'CHECK_VIOLATION', message: 'Input violates a database constraint.' },
  '42501': { status: 403, code: 'FORBIDDEN_DB_POLICY', message: 'Operation blocked by database security policy.' },
};

/**
 * Registers Fastify's centralized error handler and 404 not-found handler.
 */
export function registerErrorHandlers(app) {
  app.setNotFoundHandler((request, reply) => {
    return reply.code(404).send({
      success: false,
      error: {
        code: 'ROUTE_NOT_FOUND',
        message: `Route ${request.method} ${request.url} not found.`,
        correlationId: request.id,
      },
    });
  });

  app.setErrorHandler((error, request, reply) => {
    // 1. Operational ApiError
    if (error instanceof ApiError) {
      return reply.code(error.statusCode).send({
        success: false,
        error: {
          code: error.code,
          message: error.message,
          ...(error.details ? { details: error.details } : {}),
          correlationId: request.id,
        },
      });
    }

    // 2. Zod validation errors
    if (error instanceof ZodError) {
      const issues = error.issues.map((issue) => ({
        path: issue.path.join('.'),
        message: issue.message,
      }));
      return reply.code(400).send({
        success: false,
        error: {
          code: 'VALIDATION_ERROR',
          message: 'Request validation failed.',
          details: issues,
          correlationId: request.id,
        },
      });
    }

    // 3. PostgreSQL driver errors
    if (error?.code && PG_ERROR_MAP[error.code]) {
      const mapped = PG_ERROR_MAP[error.code];
      return reply.code(mapped.status).send({
        success: false,
        error: {
          code: mapped.code,
          message: mapped.message,
          correlationId: request.id,
        },
      });
    }

    // 4. Fastify built-in HTTP errors (rate limit, malformed JSON, payload too large)
    if (error?.statusCode && error.statusCode >= 400 && error.statusCode < 500) {
      return reply.code(error.statusCode).send({
        success: false,
        error: {
          code: error.code ?? 'REQUEST_ERROR',
          message: error.message,
          correlationId: request.id,
        },
      });
    }

    // 5. Unexpected 500 errors
    request.log.error({ err: error, correlationId: request.id }, 'Unhandled server error');
    const isProd = process.env.NODE_ENV === 'production';
    return reply.code(500).send({
      success: false,
      error: {
        code: 'INTERNAL_ERROR',
        message: isProd ? 'An unexpected internal error occurred.' : error.message,
        correlationId: request.id,
      },
    });
  });
}
