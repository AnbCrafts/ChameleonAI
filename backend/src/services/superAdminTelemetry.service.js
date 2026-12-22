import { controlPool } from '../db/pools.db.js';
import { ApiError } from '../utils/apiError.utils.js';

export async function getPlatformOverview() {
  const [tenantStats, botStats, outboxStats] = await Promise.all([
    controlPool.query(`
      SELECT
        COUNT(*)::int AS total_tenants,
        COUNT(*) FILTER (WHERE status = 'active')::int AS active_tenants,
        COUNT(*) FILTER (WHERE status = 'trial')::int AS trial_tenants,
        COUNT(*) FILTER (WHERE status = 'suspended')::int AS suspended_tenants,
        COUNT(*) FILTER (WHERE tenancy_mode = 'dedicated_db')::int AS dedicated_db_tenants
      FROM tenants
      WHERE status <> 'archived'
    `),
    controlPool.query(`
      SELECT
        COUNT(*)::int AS total_bots,
        COUNT(*) FILTER (WHERE status = 'live')::int AS live_bots
      FROM chatbots
      WHERE status <> 'archived'
    `),
    controlPool.query(`
      SELECT
        COUNT(*) FILTER (WHERE status = 'pending')::int AS pending_outbox,
        COUNT(*) FILTER (WHERE status = 'failed')::int AS failed_outbox
      FROM outbox_events
    `),
  ]);

  return {
    tenants: tenantStats.rows[0],
    chatbots: botStats.rows[0],
    outbox: outboxStats.rows[0],
    infrastructure: {
      postgresControl: 'healthy',
    },
  };
}

export async function getDbTelemetry() {
  const { rows: dbSizeRows } = await controlPool.query(
    `SELECT current_database() AS db_name, pg_database_size(current_database())::bigint AS size_bytes`
  );

  let slowQueries = [];
  try {
    const { rows } = await controlPool.query(`
      SELECT queryid::text, LEFT(query, 180) AS query_snippet, calls::int,
             ROUND(mean_exec_time::numeric, 2) AS mean_ms,
             ROUND(max_exec_time::numeric, 2) AS max_ms
      FROM pg_stat_statements
      ORDER BY mean_exec_time DESC
      LIMIT 10
    `);
    slowQueries = rows;
  } catch {
    slowQueries = [];
  }

  const { rows: noisyTenants } = await controlPool.query(`
    SELECT t.id, t.name, t.slug, t.tenancy_mode, COUNT(c.id)::int AS bot_count
    FROM tenants t
    LEFT JOIN chatbots c ON c.tenant_id = t.id AND c.status <> 'archived'
    GROUP BY t.id
    ORDER BY bot_count DESC
    LIMIT 10
  `);

  return {
    database: dbSizeRows[0],
    slowQueries,
    topTenantsByBots: noisyTenants,
  };
}

export async function listDlqMessages() {
  const { rows } = await controlPool.query(`
    SELECT id, aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id, retry_count, created_at
    FROM outbox_events
    WHERE status = 'failed'
    ORDER BY created_at DESC
    LIMIT 50
  `);
  return rows;
}

export async function replayDlqMessage(msgId) {
  const res = await controlPool.query(
    `UPDATE outbox_events
     SET status = 'pending', retry_count = 0
     WHERE id = $1 AND status = 'failed'
     RETURNING id`,
    [msgId]
  );
  if (res.rowCount === 0) {
    throw ApiError.notFound('Failed outbox/DLQ message not found.');
  }
  return res.rows[0];
}

export async function discardDlqMessage(msgId) {
  const res = await controlPool.query(
    `DELETE FROM outbox_events WHERE id = $1 AND status = 'failed'`,
    [msgId]
  );
  if (res.rowCount === 0) {
    throw ApiError.notFound('Failed outbox/DLQ message not found.');
  }
}
