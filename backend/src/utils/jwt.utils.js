import { SignJWT, jwtVerify, generateKeyPair, exportJWK, importPKCS8, importSPKI } from 'jose';
import { ulid } from 'ulid';
import { envConfig } from '../configs/env.config.js';

const ALG = 'RS256';
const ISSUER = envConfig.JWT_ISSUER;
const AUDIENCE = envConfig.JWT_AUDIENCE;
const ACCESS_TTL_SEC = envConfig.JWT_ACCESS_TTL_SECONDS;

let keyStatePromise = null;

/**
 * Lazily loads RS256 keypair from envConfig (JWT_PRIVATE_KEY / JWT_PUBLIC_KEY)
 * or generates an ephemeral dev keypair if not provided.
 */
async function getKeys() {
  if (!keyStatePromise) {
    keyStatePromise = (async () => {
      let privateKey;
      let publicKey;

      if (envConfig.JWT_PRIVATE_KEY && envConfig.JWT_PUBLIC_KEY) {
        privateKey = await importPKCS8(envConfig.JWT_PRIVATE_KEY.replace(/\\n/g, '\n'), ALG);
        publicKey = await importSPKI(envConfig.JWT_PUBLIC_KEY.replace(/\\n/g, '\n'), ALG);
      } else {
        const pair = await generateKeyPair(ALG);
        privateKey = pair.privateKey;
        publicKey = pair.publicKey;
      }

      const publicJwk = await exportJWK(publicKey);
      const kid = envConfig.JWT_KEY_ID;
      publicJwk.kid = kid;
      publicJwk.alg = ALG;
      publicJwk.use = 'sig';

      return { privateKey, publicKey, publicJwk, kid };
    })();
  }
  return keyStatePromise;
}

export async function signAccessToken({ userId, email, isSuperAdmin = false, tenantId = null, role = null }) {
  const { privateKey, kid } = await getKeys();
  return new SignJWT({
    email,
    is_super_admin: Boolean(isSuperAdmin),
    tenant_id: tenantId,
    role,
  })
    .setProtectedHeader({ alg: ALG, kid })
    .setSubject(userId)
    .setIssuer(ISSUER)
    .setAudience(AUDIENCE)
    .setJti(`jti_${ulid().toLowerCase()}`)
    .setIssuedAt()
    .setExpirationTime(`${ACCESS_TTL_SEC}s`)
    .sign(privateKey);
}

export async function verifyAccessToken(token) {
  const { publicKey } = await getKeys();
  const { payload } = await jwtVerify(token, publicKey, {
    issuer: ISSUER,
    audience: AUDIENCE,
  });
  return payload;
}

export async function getJwks() {
  const { publicJwk } = await getKeys();
  return { keys: [publicJwk] };
}
