import { controlPool } from '../db/pools.db.js';
import { ApiError } from '../utils/apiError.utils.js';

export async function getSalesSummary() {
  const [mrrRes, tierRes, invoiceRes] = await Promise.all([
    controlPool.query(`
      SELECT
        COALESCE(SUM(p.monthly_base_cents) FILTER (WHERE s.status = 'active'), 0)::bigint AS mrr_cents,
        COUNT(*) FILTER (WHERE s.status = 'active')::int AS active_subscriptions,
        COUNT(*) FILTER (WHERE s.status = 'trialing')::int AS trialing_subscriptions,
        COUNT(*) FILTER (WHERE s.status = 'past_due')::int AS past_due_subscriptions
      FROM subscriptions s
      JOIN plans p ON p.id = s.plan_id
    `),
    controlPool.query(`
      SELECT p.code, p.name, COUNT(s.id)::int AS subscriber_count,
             COALESCE(SUM(p.monthly_base_cents), 0)::bigint AS tier_mrr_cents
      FROM plans p
      LEFT JOIN subscriptions s ON s.plan_id = p.id AND s.status = 'active'
      GROUP BY p.id
      ORDER BY p.monthly_base_cents ASC
    `),
    controlPool.query(`
      SELECT COALESCE(SUM(total_cents), 0)::bigint AS collected_30d_cents
      FROM invoices
      WHERE status = 'paid' AND paid_at >= NOW() - INTERVAL '30 days'
    `),
  ]);

  const mrrCents = Number(mrrRes.rows[0].mrr_cents);
  return {
    mrrCents,
    arrCents: mrrCents * 12,
    collected30dCents: Number(invoiceRes.rows[0].collected_30d_cents),
    subscriptions: {
      active: mrrRes.rows[0].active_subscriptions,
      trialing: mrrRes.rows[0].trialing_subscriptions,
      pastDue: mrrRes.rows[0].past_due_subscriptions,
    },
    revenueByPlan: tierRes.rows,
  };
}

export async function listSubscriptions({ cursor, limit = 25 }) {
  const params = [limit + 1];
  let cursorClause = '';

  if (cursor) {
    params.push(cursor);
    cursorClause = `WHERE s.created_at < $2::timestamptz`;
  }

  const { rows } = await controlPool.query(
    `SELECT s.id, s.tenant_id, t.name AS tenant_name, t.slug AS tenant_slug, t.tenancy_mode,
            p.code AS plan_code, p.name AS plan_name, p.monthly_base_cents,
            s.status, s.billing_cycle, s.current_period_start, s.current_period_end, s.created_at
     FROM subscriptions s
     JOIN tenants t ON t.id = s.tenant_id
     JOIN plans p ON p.id = s.plan_id
     ${cursorClause}
     ORDER BY s.created_at DESC
     LIMIT $1`,
    params
  );

  const hasMore = rows.length > limit;
  const items = hasMore ? rows.slice(0, limit) : rows;
  const nextCursor = hasMore ? items[items.length - 1].created_at.toISOString() : null;

  return { items, nextCursor, hasMore };
}

export async function listPlans() {
  const { rows } = await controlPool.query(
    `SELECT * FROM plans ORDER BY monthly_base_cents ASC`
  );
  return rows;
}

export async function createPlan(data) {
  const { rows } = await controlPool.query(
    `INSERT INTO plans (
       code, name, monthly_base_cents, included_bots, included_tokens_monthly,
       included_storage_mb, overage_per_1m_tokens_cents, dedicated_db_addon_cents,
       features_jsonb, is_public, is_active
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
     RETURNING *`,
    [
      data.code,
      data.name,
      data.monthly_base_cents,
      data.included_bots,
      data.included_tokens_monthly,
      data.included_storage_mb,
      data.overage_per_1m_tokens_cents,
      data.dedicated_db_addon_cents,
      data.features_jsonb ?? {},
      data.is_public ?? true,
      data.is_active ?? true,
    ]
  );
  return rows[0];
}

export async function updatePlan(planId, data) {
  const allowed = [
    'name',
    'monthly_base_cents',
    'included_bots',
    'included_tokens_monthly',
    'included_storage_mb',
    'overage_per_1m_tokens_cents',
    'dedicated_db_addon_cents',
    'features_jsonb',
    'is_public',
    'is_active',
  ];

  const sets = [];
  const params = [];
  let idx = 1;

  for (const key of allowed) {
    if (data[key] !== undefined) {
      sets.push(`${key} = $${idx++}`);
      params.push(data[key]);
    }
  }

  if (sets.length === 0) {
    throw ApiError.badRequest('No valid plan fields provided to update.');
  }

  sets.push(`updated_at = NOW()`);
  params.push(planId);

  const { rows } = await controlPool.query(
    `UPDATE plans SET ${sets.join(', ')} WHERE id = $${idx} RETURNING *`,
    params
  );
  if (rows.length === 0) {
    throw ApiError.notFound('Plan not found.');
  }
  return rows[0];
}
