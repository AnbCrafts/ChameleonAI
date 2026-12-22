-- Database: platform_control_db
-- Immutable audit log of plan upgrades, downgrades, and tier transitions.

CREATE TABLE IF NOT EXISTS plan_history (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id        UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    subscription_id  UUID NOT NULL REFERENCES subscriptions(id) ON DELETE CASCADE,
    from_plan_id     UUID REFERENCES plans(id) ON DELETE SET NULL,
    to_plan_id       UUID NOT NULL REFERENCES plans(id) ON DELETE RESTRICT,
    reason           TEXT,
    changed_by       UUID REFERENCES users(id) ON DELETE SET NULL,
    effective_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_plan_history_tenant_time
    ON plan_history (tenant_id, effective_at DESC);
