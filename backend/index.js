import 'dotenv/config';
import Fastify from 'fastify';
import cors from '@fastify/cors';
import helmet from '@fastify/helmet';
import sensible from '@fastify/sensible';
import { ulid } from 'ulid';

const PORT = Number(process.env.PORT ?? 4000);
const HOST = process.env.HOST ?? '0.0.0.0';
const NODE_ENV = process.env.NODE_ENV ?? 'development';

const app = Fastify({
  logger: {
    level: process.env.LOG_LEVEL ?? 'info',
    ...(NODE_ENV !== 'production'
      ? {
          transport: {
            target: 'pino-pretty',
            options: {
              colorize: true,
              translateTime: 'SYS:standard',
              ignore: 'pid,hostname',
            },
          },
        }
      : {}),
  },
  // Propagate incoming x-correlation-id or mint a sortable ULID per request
  genReqId: (req) => {
    const incoming = req.headers['x-correlation-id'];
    return typeof incoming === 'string' && incoming.trim().length > 0
      ? incoming.trim()
      : `req_${ulid().toLowerCase()}`;
  },
});

// Core security & utility plugins
await app.register(helmet);
await app.register(cors, {
  origin: NODE_ENV === 'production' ? false : true, // Replaced per-tenant via allowed_origins in Gateway
});
await app.register(sensible);

// Echo x-correlation-id back on every response for distributed tracing
app.addHook('onSend', async (request, reply, payload) => {
  reply.header('x-correlation-id', request.id);
  return payload;
});

// Health & readiness probe
app.get('/health', async (request) => {
  return {
    status: 'ok',
    service: 'chameleonai-backend',
    environment: NODE_ENV,
    correlationId: request.id,
    uptimeSeconds: Math.round(process.uptime()),
    timestamp: new Date().toISOString(),
  };
});

// Sample tenant-aware status route (preview of Gateway slug resolution)
app.get('/v1/bots/:slug/ping', async (request) => {
  const { slug } = request.params;
  return {
    ok: true,
    botSlug: slug,
    message: `ChameleonAI backend bootstrap is ready for tenant '${slug}'.`,
    correlationId: request.id,
  };
});

// Graceful shutdown so active connections & DB pools drain cleanly
const shutdown = async (signal) => {
  app.log.info({ signal }, 'Received shutdown signal, closing Fastify server...');
  try {
    await app.close();
    app.log.info('Server closed cleanly.');
    process.exit(0);
  } catch (err) {
    app.log.error({ err }, 'Error during graceful shutdown');
    process.exit(1);
  }
};

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));

try {
  await app.listen({ port: PORT, host: HOST });
} catch (err) {
  app.log.error({ err }, 'Failed to start server');
  process.exit(1);
}
