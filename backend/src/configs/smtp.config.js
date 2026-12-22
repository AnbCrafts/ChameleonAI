import { envConfig } from './env.config.js';

export const smtpConfig = {
  host: envConfig.SMTP_HOST,
  port: envConfig.SMTP_PORT,
  secure: envConfig.SMTP_SECURE,
  auth: {
    user: envConfig.SMTP_USER ?? '',
    pass: envConfig.SMTP_PASS ?? '',
  },
  from: envConfig.SMTP_FROM,
};
