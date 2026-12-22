import { envConfig } from './env.config.js';

export const oauthConfig = {
  google: {
    clientId: envConfig.GOOGLE_CLIENT_ID ?? '',
    clientSecret: envConfig.GOOGLE_CLIENT_SECRET ?? '',
    callbackUrl: envConfig.GOOGLE_CALLBACK_URL,
    authUrl: 'https://accounts.google.com/o/oauth2/v2/auth',
    tokenUrl: 'https://oauth2.googleapis.com/token',
    userInfoUrl: 'https://openidconnect.googleapis.com/v1/userinfo',
    scopes: ['openid', 'email', 'profile'],
  },
};
