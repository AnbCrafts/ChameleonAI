import { envConfig } from '../configs/env.config.js';
import { ApiError } from '../utils/apiError.utils.js';
import { asyncHandler } from '../utils/asyncHandler.utils.js';
import { sendCreated, sendSuccess } from '../utils/apiResponse.utils.js';
import * as authService from '../services/auth.service.js';

export const register = asyncHandler(async (request, reply) => {
  const data = await authService.registerUser({
    ...request.body,
    ipAddress: request.ip,
    userAgent: request.headers['user-agent'],
  });
  return sendCreated(reply, { message: 'Account created successfully', data });
});

export const login = asyncHandler(async (request, reply) => {
  const data = await authService.loginUser({
    ...request.body,
    ipAddress: request.ip,
    userAgent: request.headers['user-agent'],
  });
  return sendSuccess(reply, {
    message: data.mfaRequired ? 'MFA verification required' : 'Login successful',
    data,
  });
});

export const googleRedirect = asyncHandler(async (_request, reply) => {
  const url = authService.getGoogleAuthUrl();
  return reply.redirect(url);
});

export const googleCallback = asyncHandler(async (request, reply) => {
  const { code, error } = request.query;
  if (error || !code) {
    throw ApiError.unauthorized('Google OAuth authorization failed or was cancelled.');
  }

  const data = await authService.handleGoogleCallback({
    code,
    ipAddress: request.ip,
    userAgent: request.headers['user-agent'],
  });

  const redirectUrl = new URL('/auth/callback', envConfig.FRONTEND_URL);
  redirectUrl.searchParams.set('accessToken', data.accessToken);
  redirectUrl.searchParams.set('refreshToken', data.refreshToken);
  return reply.redirect(redirectUrl.toString());
});

export const setupMfa = asyncHandler(async (request, reply) => {
  const data = await authService.setupMfa(request.user.id, request.user.email);
  return sendSuccess(reply, { message: 'MFA setup initialized', data });
});

export const verifyMfa = asyncHandler(async (request, reply) => {
  const data = await authService.verifyMfaLogin({
    mfaToken: request.body.mfa_token,
    code: request.body.code,
    ipAddress: request.ip,
    userAgent: request.headers['user-agent'],
  });
  return sendSuccess(reply, { message: 'MFA verified', data });
});

export const refreshToken = asyncHandler(async (request, reply) => {
  const data = await authService.rotateRefreshToken({
    refreshToken: request.body.refresh_token,
    ipAddress: request.ip,
    userAgent: request.headers['user-agent'],
  });
  return sendSuccess(reply, { message: 'Token rotated', data });
});

export const logout = asyncHandler(async (request, reply) => {
  await authService.logoutUser({
    userId: request.user.id,
    refreshToken: request.body?.refresh_token,
  });
  return sendSuccess(reply, { message: 'Logged out successfully' });
});

export const getProfile = asyncHandler(async (request, reply) => {
  const data = await authService.getUserProfile(request.user.id);
  return sendSuccess(reply, { data });
});

export const listSessions = asyncHandler(async (request, reply) => {
  const data = await authService.listUserSessions(request.user.id);
  return sendSuccess(reply, { data });
});

export const revokeSession = asyncHandler(async (request, reply) => {
  await authService.revokeUserSession(request.user.id, request.params.sessionId);
  return sendSuccess(reply, { message: 'Session revoked' });
});

export const acceptInvitation = asyncHandler(async (request, reply) => {
  const data = await authService.acceptTeamInvite({
    token: request.body.token,
    userId: request.user.id,
  });
  return sendSuccess(reply, { message: 'Team invitation accepted', data });
});
