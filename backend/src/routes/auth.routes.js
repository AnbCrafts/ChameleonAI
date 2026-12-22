import {
  register,
  login,
  googleRedirect,
  googleCallback,
  setupMfa,
  verifyMfa,
  refreshToken,
  logout,
  getProfile,
  listSessions,
  revokeSession,
  acceptInvitation,
} from '../controllers/auth.controller.js';
import { authenticate } from '../middlewares/authenticate.middleware.js';
import { validate } from '../middlewares/validate.middleware.js';
import { registerUserSchema, loginUserSchema, verifyMfaSchema } from '../validations/users.validation.js';
import { rotateRefreshTokenSchema } from '../validations/refreshTokens.validation.js';
import { revokeSessionParamsSchema } from '../validations/userSessions.validation.js';
import { acceptTeamInviteSchema } from '../validations/teamInvitations.validation.js';

export async function authRoutes(app) {
  app.post('/v1/auth/register', { preHandler: [validate({ body: registerUserSchema })] }, register);
  app.post('/v1/auth/login', { preHandler: [validate({ body: loginUserSchema })] }, login);

  // Google OAuth 2.0
  app.get('/v1/auth/google', googleRedirect);
  app.get('/v1/auth/google/callback', googleCallback);

  // MFA & Token Rotation
  app.post('/v1/auth/mfa/setup', { preHandler: [authenticate] }, setupMfa);
  app.post('/v1/auth/mfa/verify', { preHandler: [validate({ body: verifyMfaSchema })] }, verifyMfa);
  app.post('/v1/auth/refresh', { preHandler: [validate({ body: rotateRefreshTokenSchema })] }, refreshToken);
  app.post('/v1/auth/logout', { preHandler: [authenticate] }, logout);

  // Profile, Sessions & Invites
  app.get('/v1/auth/me', { preHandler: [authenticate] }, getProfile);
  app.get('/v1/auth/sessions', { preHandler: [authenticate] }, listSessions);
  app.delete(
    '/v1/auth/sessions/:sessionId',
    { preHandler: [authenticate, validate({ params: revokeSessionParamsSchema })] },
    revokeSession
  );
  app.post(
    '/v1/auth/invitations/accept',
    { preHandler: [authenticate, validate({ body: acceptTeamInviteSchema })] },
    acceptInvitation
  );
}
