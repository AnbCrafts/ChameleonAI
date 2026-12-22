import { envConfig } from './env.config.js';

export const stripeConfig = {
  publishableKey: envConfig.STRIPE_PUBLISHABLE_KEY ?? '',
  secretKey: envConfig.STRIPE_SECRET_KEY ?? '',
  webhookSecret: envConfig.STRIPE_WEBHOOK_SECRET ?? '',
};
