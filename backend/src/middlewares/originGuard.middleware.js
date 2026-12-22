import { ApiError } from '../utils/apiError.utils.js';

/**
 * Anti-spoofing origin & widget-key guard for public/widget endpoints.
 * Expects request.botRuntime (populated from Redis/Control Plane) to contain
 * { tenantId, botId, allowedOrigins, publicWidgetKey, status }.
 */
export async function enforceOriginAndWidgetKey(request) {
  const runtime = request.botRuntime;
  if (!runtime) {
    throw ApiError.notFound('Chatbot not found.');
  }

  if (runtime.status !== 'live') {
    throw ApiError.forbidden('This chatbot is currently paused or unavailable.');
  }

  const widgetKey = request.headers['x-bot-key'];
  if (!widgetKey || widgetKey !== runtime.publicWidgetKey) {
    throw ApiError.unauthorized('Invalid or missing public widget key.', 'INVALID_WIDGET_KEY');
  }

  const origin = request.headers.origin;
  const allowlist = runtime.allowedOrigins ?? [];

  // Enforce strict origin allowlist whenever Origin header is present or allowlist is configured
  if (allowlist.length > 0 && (!origin || !allowlist.includes(origin))) {
    throw ApiError.forbidden(
      `Origin '${origin ?? 'unknown'}' is not in this bot's allowed_origins list.`,
      'ORIGIN_NOT_ALLOWED'
    );
  }
}
