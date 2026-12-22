import pg from 'pg';
import { LRUCache } from 'lru-cache';
import { dbConfig } from '../configs/db.config.js';

const { Pool } = pg;

export const controlPool = new Pool(dbConfig.control);
export const dataRwPool = new Pool(dbConfig.dataRw);
export const dataRoPool = new Pool(dbConfig.dataRo);

/**
 * Bounded LRU pool registry for Enterprise `dedicated_db` tenants (db_t_<ulid>).
 * Evicted pools are drained cleanly via pool.end().
 */
const dedicatedPools = new LRUCache({
  max: dbConfig.dedicatedPoolMaxEntries,
  dispose: (pool) => {
    pool.end().catch(() => {});
  },
});

export function getDedicatedTenantPool(dbName, mode = 'rw') {
  if (!/^db_t_[a-z0-9]{16,32}$/.test(dbName)) {
    throw new Error(`Invalid dedicated tenant database identifier: ${dbName}`);
  }

  const cacheKey = `${mode}:${dbName}`;
  const existing = dedicatedPools.get(cacheKey);
  if (existing) return existing;

  const baseConfig = mode === 'ro' ? dbConfig.dataRo : dbConfig.dataRw;
  const parsed = new URL(baseConfig.connectionString);
  parsed.pathname = `/${dbName}`;

  const pool = new Pool({
    ...baseConfig,
    connectionString: parsed.toString(),
    max: dbConfig.dedicatedPoolMaxConnections,
  });
  dedicatedPools.set(cacheKey, pool);
  return pool;
}

export async function closeAllPools() {
  const closers = [controlPool.end(), dataRwPool.end(), dataRoPool.end()];
  for (const pool of dedicatedPools.values()) {
    closers.push(pool.end());
  }
  dedicatedPools.clear();
  await Promise.allSettled(closers);
}
