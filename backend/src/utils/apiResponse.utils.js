/**
 * Standardized success & cursor-paginated response helpers.
 * Automatically attaches request correlationId for distributed tracing.
 */

export function sendSuccess(reply, { statusCode = 200, message = 'OK', data = null, meta = undefined } = {}) {
  const payload = {
    success: true,
    message,
    data,
    correlationId: reply.request?.id ?? null,
  };

  if (meta !== undefined) {
    payload.meta = meta;
  }

  return reply.code(statusCode).send(payload);
}

export function sendCreated(reply, { message = 'Created', data = null } = {}) {
  return sendSuccess(reply, { statusCode: 201, message, data });
}

export function sendPaginated(reply, { data = [], nextCursor = null, hasMore = false, message = 'OK' } = {}) {
  return sendSuccess(reply, {
    statusCode: 200,
    message,
    data,
    meta: {
      count: data.length,
      hasMore,
      nextCursor,
    },
  });
}
