import crypto from 'node:crypto';

/**
 * Cryptographic helpers for token hashing, API/Widget key generation, and HMAC verification.
 */

export function sha256Hex(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

export function generateOpaqueToken(bytes = 32) {
  return crypto.randomBytes(bytes).toString('base64url');
}

export function generateScopedKey(prefix) {
  const shortTag = crypto.randomBytes(3).toString('hex');
  const secret = crypto.randomBytes(24).toString('base64url');
  const keyPrefix = `${prefix}_${shortTag}`;
  const fullKey = `${keyPrefix}_${secret}`;

  return {
    fullKey,
    keyPrefix,
    keyHash: sha256Hex(fullKey),
  };
}

export function verifyHmacSha256(rawPayload, signatureHex, secret) {
  const expected = crypto.createHmac('sha256', secret).update(rawPayload).digest('hex');
  const a = Buffer.from(signatureHex, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}
