import crypto from 'node:crypto';
import argon2 from 'argon2';
import { authenticator } from 'otplib';
import { controlPool } from '../db/pools.db.js';
import { withTx } from '../db/tx.db.js';
import { envConfig } from '../configs/env.config.js';
import { oauthConfig } from '../configs/oauth.config.js';
import { ApiError } from '../utils/apiError.utils.js';
import { generateOpaqueToken, sha256Hex } from '../utils/crypto.utils.js';
import { signAccessToken, verifyAccessToken } from '../utils/jwt.utils.js';
import { sendWelcomeEmail } from './email.service.js';

const REFRESH_TTL_DAYS = envConfig.JWT_REFRESH_TTL_DAYS;

async function issueAuthTokens(client, { user, ipAddress, userAgent }) {
  const { rows: memberships } = await client.query(
    `SELECT tm.tenant_id, tm.role, t.slug AS tenant_slug, t.name AS tenant_name
     FROM tenant_memberships tm
     JOIN tenants t ON t.id = tm.tenant_id
     WHERE tm.user_id = $1 AND t.status <> 'archived'
     ORDER BY tm.created_at ASC
     LIMIT 1`,
    [user.id]
  );

  const primary = memberships[0] ?? null;
  const accessToken = await signAccessToken({
    userId: user.id,
    email: user.email,
    isSuperAdmin: user.is_super_admin,
    tenantId: primary?.tenant_id ?? null,
    role: primary?.role ?? null,
  });

  const refreshToken = generateOpaqueToken(32);
  const refreshHash = sha256Hex(refreshToken);
  const familyId = crypto.randomUUID();
  const expiresAt = new Date(Date.now() + REFRESH_TTL_DAYS * 86_400_000);

  await client.query(
    `INSERT INTO refresh_tokens (user_id, family_id, token_hash, ip_address, user_agent, expires_at)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [user.id, familyId, refreshHash, ipAddress ?? null, userAgent ?? null, expiresAt]
  );

  await client.query(
    `INSERT INTO user_sessions (user_id, tenant_id, ip_address, device_label, expires_at)
     VALUES ($1, $2, $3, $4, $5)`,
    [user.id, primary?.tenant_id ?? null, ipAddress ?? null, (userAgent ?? 'web').slice(0, 120), expiresAt]
  );

  return {
    accessToken,
    refreshToken,
    user: {
      id: user.id,
      email: user.email,
      fullName: user.full_name,
      isSuperAdmin: user.is_super_admin,
      mfaEnabled: user.mfa_enabled,
      tenantId: primary?.tenant_id ?? null,
      tenantSlug: primary?.tenant_slug ?? null,
      role: primary?.role ?? null,
    },
  };
}

export async function registerUser({
  email,
  full_name,
  password,
  organization_name,
  organization_slug,
  ipAddress,
  userAgent,
}) {
  const passwordHash = await argon2.hash(password, { type: argon2.argon2id });

  const result = await withTx(controlPool, async (client) => {
    const existing = await client.query(`SELECT id FROM users WHERE email = $1`, [email]);
    if (existing.rowCount > 0) {
      throw ApiError.conflict('An account with this email already exists.');
    }

    const { rows: userRows } = await client.query(
      `INSERT INTO users (email, full_name, password_hash)
       VALUES ($1, $2, $3)
       RETURNING id, email, full_name, is_super_admin, mfa_enabled, status`,
      [email, full_name, passwordHash]
    );
    const user = userRows[0];

    if (organization_name && organization_slug) {
      const { rows: planRows } = await client.query(
        `SELECT id FROM plans WHERE is_active = TRUE ORDER BY monthly_base_cents ASC LIMIT 1`
      );
      if (planRows.length === 0) {
        throw ApiError.internal('No active plans configured for onboarding.');
      }

      await client.query(
        `CALL sp_admin_onboard_tenant($1, $2, $3, $4, $5, $6, $7, NULL, NULL, NULL)`,
        [organization_name, organization_slug, 'shared_rls', null, email, user.id, planRows[0].id]
      );
    }

    return issueAuthTokens(client, { user, ipAddress, userAgent });
  });

  sendWelcomeEmail({ to: email, fullName: full_name }).catch(() => {});
  return result;
}

export async function loginUser({ email, password, ipAddress, userAgent }) {
  return withTx(controlPool, async (client) => {
    const { rows } = await client.query(
      `SELECT id, email, full_name, password_hash, is_super_admin, mfa_enabled, status
       FROM users
       WHERE email = $1`,
      [email]
    );

    if (rows.length === 0) {
      throw ApiError.unauthorized('Invalid email or password.');
    }

    const user = rows[0];
    if (user.status !== 'active') {
      throw ApiError.forbidden(`Account is ${user.status}.`);
    }

    const valid = await argon2.verify(user.password_hash, password);
    if (!valid) {
      throw ApiError.unauthorized('Invalid email or password.');
    }

    if (user.mfa_enabled) {
      const mfaToken = await signAccessToken({
        userId: user.id,
        email: user.email,
        isSuperAdmin: false,
        tenantId: null,
        role: 'mfa_pending',
      });
      return { mfaRequired: true, mfaToken };
    }

    await client.query(`UPDATE users SET last_login_at = NOW() WHERE id = $1`, [user.id]);
    return issueAuthTokens(client, { user, ipAddress, userAgent });
  });
}

export function getGoogleAuthUrl() {
  const { clientId, callbackUrl, authUrl, scopes } = oauthConfig.google;
  if (!clientId) {
    throw ApiError.internal('Google OAuth is not configured.');
  }

  const params = new URLSearchParams({
    client_id: clientId,
    redirect_uri: callbackUrl,
    response_type: 'code',
    scope: scopes.join(' '),
    access_type: 'offline',
    prompt: 'consent',
  });

  return `${authUrl}?${params.toString()}`;
}

export async function handleGoogleCallback({ code, ipAddress, userAgent }) {
  const { clientId, clientSecret, callbackUrl, tokenUrl, userInfoUrl } = oauthConfig.google;
  if (!clientId || !clientSecret) {
    throw ApiError.internal('Google OAuth is not configured.');
  }

  const tokenRes = await fetch(tokenUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      code,
      client_id: clientId,
      client_secret: clientSecret,
      redirect_uri: callbackUrl,
      grant_type: 'authorization_code',
    }),
  });

  if (!tokenRes.ok) {
    throw ApiError.unauthorized('Failed to exchange Google OAuth authorization code.');
  }

  const tokenJson = await tokenRes.json();
  const profileRes = await fetch(userInfoUrl, {
    headers: { Authorization: `Bearer ${tokenJson.access_token}` },
  });

  if (!profileRes.ok) {
    throw ApiError.unauthorized('Failed to fetch Google user profile.');
  }

  const profile = await profileRes.json();
  if (!profile.email || !profile.email_verified) {
    throw ApiError.unauthorized('Google account email is not verified.');
  }

  return withTx(controlPool, async (client) => {
    let { rows } = await client.query(
      `SELECT id, email, full_name, is_super_admin, mfa_enabled, status
       FROM users WHERE email = $1`,
      [profile.email]
    );

    let user = rows[0];
    if (!user) {
      const placeholderHash = await argon2.hash(generateOpaqueToken(32), { type: argon2.argon2id });
      const inserted = await client.query(
        `INSERT INTO users (email, full_name, password_hash, last_login_at)
         VALUES ($1, $2, $3, NOW())
         RETURNING id, email, full_name, is_super_admin, mfa_enabled, status`,
        [profile.email, profile.name ?? profile.email.split('@')[0], placeholderHash]
      );
      user = inserted.rows[0];
    } else {
      if (user.status !== 'active') {
        throw ApiError.forbidden(`Account is ${user.status}.`);
      }
      await client.query(`UPDATE users SET last_login_at = NOW() WHERE id = $1`, [user.id]);
    }

    return issueAuthTokens(client, { user, ipAddress, userAgent });
  });
}

export async function setupMfa(userId, email) {
  const secret = authenticator.generateSecret();
  const otpauthUrl = authenticator.keyuri(email, 'ChameleonAI', secret);

  await controlPool.query(
    `UPDATE users SET mfa_secret_enc = $1, updated_at = NOW() WHERE id = $2`,
    [secret, userId]
  );

  return { secret, otpauthUrl };
}

export async function verifyMfaLogin({ mfaToken, code, ipAddress, userAgent }) {
  let payload;
  try {
    payload = await verifyAccessToken(mfaToken);
  } catch {
    throw ApiError.unauthorized('MFA token is invalid or expired.');
  }

  if (payload.role !== 'mfa_pending') {
    throw ApiError.unauthorized('Invalid MFA challenge token.');
  }

  return withTx(controlPool, async (client) => {
    const { rows } = await client.query(
      `SELECT id, email, full_name, is_super_admin, mfa_enabled, mfa_secret_enc, status
       FROM users WHERE id = $1`,
      [payload.sub]
    );
    const user = rows[0];
    if (!user || !user.mfa_secret_enc) {
      throw ApiError.unauthorized('MFA is not configured for this user.');
    }

    const isValid = authenticator.check(code, user.mfa_secret_enc);
    if (!isValid) {
      throw ApiError.unauthorized('Invalid 6-digit MFA code.');
    }

    if (!user.mfa_enabled) {
      await client.query(`UPDATE users SET mfa_enabled = TRUE WHERE id = $1`, [user.id]);
      user.mfa_enabled = true;
    }

    await client.query(`UPDATE users SET last_login_at = NOW() WHERE id = $1`, [user.id]);
    return issueAuthTokens(client, { user, ipAddress, userAgent });
  });
}

export async function rotateRefreshToken({ refreshToken, ipAddress, userAgent }) {
  const oldHash = sha256Hex(refreshToken);
  const newRefreshToken = generateOpaqueToken(32);
  const newHash = sha256Hex(newRefreshToken);
  const newExpiresAt = new Date(Date.now() + REFRESH_TTL_DAYS * 86_400_000);

  return withTx(controlPool, async (client) => {
    const { rows: procRows } = await client.query(
      `CALL sp_auth_rotate_refresh_token($1, $2, $3, $4, $5, NULL, NULL, NULL)`,
      [oldHash, newHash, newExpiresAt, ipAddress ?? null, userAgent ?? null]
    );
    const { o_user_id, o_reuse_detected } = procRows[0];

    if (o_reuse_detected) {
      throw ApiError.unauthorized('Refresh token reuse detected. Token family revoked.');
    }

    const { rows: userRows } = await client.query(
      `SELECT id, email, full_name, is_super_admin, mfa_enabled, status FROM users WHERE id = $1`,
      [o_user_id]
    );
    const user = userRows[0];
    if (!user || user.status !== 'active') {
      throw ApiError.unauthorized('User account is inactive.');
    }

    const { rows: memberships } = await client.query(
      `SELECT tm.tenant_id, tm.role
       FROM tenant_memberships tm
       JOIN tenants t ON t.id = tm.tenant_id
       WHERE tm.user_id = $1 AND t.status <> 'archived'
       ORDER BY tm.created_at ASC LIMIT 1`,
      [user.id]
    );
    const primary = memberships[0] ?? null;

    const accessToken = await signAccessToken({
      userId: user.id,
      email: user.email,
      isSuperAdmin: user.is_super_admin,
      tenantId: primary?.tenant_id ?? null,
      role: primary?.role ?? null,
    });

    return { accessToken, refreshToken: newRefreshToken };
  });
}

export async function logoutUser({ userId, refreshToken }) {
  if (refreshToken) {
    const tokenHash = sha256Hex(refreshToken);
    await controlPool.query(
      `UPDATE refresh_tokens
       SET revoked_at = NOW()
       WHERE family_id = (SELECT family_id FROM refresh_tokens WHERE token_hash = $1)
         AND user_id = $2`,
      [tokenHash, userId]
    );
  }

  await controlPool.query(
    `UPDATE user_sessions SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL`,
    [userId]
  );
}

export async function getUserProfile(userId) {
  const { rows: userRows } = await controlPool.query(
    `SELECT id, email, full_name, is_super_admin, mfa_enabled, status, last_login_at, created_at
     FROM users WHERE id = $1`,
    [userId]
  );
  if (userRows.length === 0) {
    throw ApiError.notFound('User not found.');
  }

  const { rows: memberships } = await controlPool.query(
    `SELECT tm.tenant_id, tm.role, t.name AS tenant_name, t.slug AS tenant_slug, t.tenancy_mode, t.status AS tenant_status
     FROM tenant_memberships tm
     JOIN tenants t ON t.id = tm.tenant_id
     WHERE tm.user_id = $1`,
    [userId]
  );

  return { ...userRows[0], memberships };
}

export async function listUserSessions(userId) {
  const { rows } = await controlPool.query(
    `SELECT id, tenant_id, ip_address, device_label, last_seen_at, expires_at, created_at
     FROM user_sessions
     WHERE user_id = $1 AND revoked_at IS NULL AND expires_at > NOW()
     ORDER BY last_seen_at DESC`,
    [userId]
  );
  return rows;
}

export async function revokeUserSession(userId, sessionId) {
  const res = await controlPool.query(
    `UPDATE user_sessions SET revoked_at = NOW()
     WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL`,
    [sessionId, userId]
  );
  if (res.rowCount === 0) {
    throw ApiError.notFound('Active session not found.');
  }
}

export async function acceptTeamInvite({ token, userId }) {
  const tokenHash = sha256Hex(token);
  const { rows } = await controlPool.query(
    `CALL sp_tenant_accept_team_invite($1, $2, NULL, NULL)`,
    [tokenHash, userId]
  );
  return {
    tenantId: rows[0].o_tenant_id,
    role: rows[0].o_role,
  };
}
