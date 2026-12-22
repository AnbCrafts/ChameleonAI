import { dataRoPool, dataRwPool, getDedicatedTenantPool } from './pools.db.js';

/**
 * Executes a callback inside an explicit ACID transaction (BEGIN / COMMIT / ROLLBACK).
 */
export async function withTx(pool, fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    throw err;
  } finally {
    client.release();
  }
}

/**
 * Executes a Data-Plane callback inside an RLS-scoped transaction.
 * Uses set_config(..., true) so settings automatically reset on COMMIT/ROLLBACK (PgBouncer safe).
 */
export async function withTenantRls(
  { tenantId, visibilityScope = 'public', mode = 'rw', dbName = null },
  fn
) {
  const pool = dbName
    ? getDedicatedTenantPool(dbName, mode)
    : mode === 'ro'
      ? dataRoPool
      : dataRwPool;

  return withTx(pool, async (client) => {
    await client.query(`SELECT set_config('app.tenant_id', $1, true)`, [tenantId]);
    await client.query(`SELECT set_config('app.visibility_scope', $1, true)`, [visibilityScope]);
    return await fn(client);
  });
}
