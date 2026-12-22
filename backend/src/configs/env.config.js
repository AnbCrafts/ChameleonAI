import { z } from 'zod';

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  HOST: z.string().default('0.0.0.0'),
  PORT: z.coerce.number().int().positive().default(4000),
  LOG_LEVEL: z.string().default('info'),
  FRONTEND_URL: z.string().url().default('http://localhost:5173'),

  // PostgreSQL & PgBouncer
  PG_HOST: z.string().default('localhost'),
  PG_PORT: z.coerce.number().int().positive().default(6432),
  PG_DIRECT_PORT: z.coerce.number().int().positive().default(5432),
  POSTGRES_CONTROL_URL: z.string().min(1),
  POSTGRES_DATA_RW_URL: z.string().min(1),
  POSTGRES_DATA_RO_URL: z.string().min(1),
  POSTGRES_PROVISIONER_URL: z.string().min(1),

  // Redis & RabbitMQ
  REDIS_URL: z.string().default('redis://localhost:6379'),
  RABBITMQ_URL: z.string().default('amqp://chameleon:changeme_rabbit@localhost:5672'),

  // MinIO
  MINIO_ENDPOINT: z.string().default('http://localhost:9000'),
  MINIO_REGION: z.string().default('us-east-1'),
  MINIO_ACCESS_KEY: z.string().default('chameleon_minio'),
  MINIO_SECRET_KEY: z.string().default('changeme_minio_secret'),
  MINIO_BUCKET: z.string().default('chameleon-knowledge'),

  // JWT & Internal Security
  JWT_ISSUER: z.string().default('https://auth.chameleonai.local'),
  JWT_AUDIENCE: z.string().default('chameleonai-api'),
  JWT_ACCESS_TTL_SECONDS: z.coerce.number().int().positive().default(900),
  JWT_REFRESH_TTL_DAYS: z.coerce.number().int().positive().default(30),
  JWT_KEY_ID: z.string().default('chameleon-key-1'),
  JWT_PRIVATE_KEY: z.string().optional(),
  JWT_PUBLIC_KEY: z.string().optional(),
  INTERNAL_SERVICE_HMAC_SECRET: z.string().min(16).default('changeme_internal_hmac_secret_min_32_chars'),

  // Google OAuth
  GOOGLE_CLIENT_ID: z.string().optional(),
  GOOGLE_CLIENT_SECRET: z.string().optional(),
  GOOGLE_CALLBACK_URL: z.string().default('http://localhost:4000/v1/auth/google/callback'),

  // SMTP
  SMTP_HOST: z.string().default('smtp.gmail.com'),
  SMTP_PORT: z.coerce.number().int().positive().default(587),
  SMTP_SECURE: z
    .string()
    .optional()
    .transform((v) => v === 'true'),
  SMTP_USER: z.string().optional(),
  SMTP_PASS: z.string().optional(),
  SMTP_FROM: z.string().default('ChameleonAI <no-reply@chameleonai.dev>'),

  // Stripe
  STRIPE_PUBLISHABLE_KEY: z.string().optional(),
  STRIPE_SECRET_KEY: z.string().optional(),
  STRIPE_WEBHOOK_SECRET: z.string().optional(),

  // AI Cluster
  AI_ORCHESTRATOR_URL: z.string().default('http://localhost:8001'),
  MCP_SERVER_URL: z.string().default('http://localhost:8002/mcp'),
});

const parsed = envSchema.safeParse(process.env);
if (!parsed.success) {
  console.error('Invalid environment configuration:', parsed.error.flatten().fieldErrors);
  process.exit(1);
}

export const envConfig = parsed.data;
