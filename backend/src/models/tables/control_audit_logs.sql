-- Database: platform_control_db
-- Tamper-evident hash-chained Control-Plane audit log (config, billing, RBAC, approvals).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS control_audit_logs (
    id             BIGSERIAL PRIMARY KEY,
    tenant_id      UUID REFERENCES tenants(id) ON DELETE SET NULL,
    actor_id       UUID REFERENCES users(id) ON DELETE SET NULL,
    actor_role     TEXT NOT NULL,
    action         TEXT NOT NULL,
    resource_type  TEXT NOT NULL,
    resource_id    TEXT,
    payload_jsonb  JSONB NOT NULL DEFAULT '{}'::jsonb,
    ip_address     INET,
    prev_hash      BYTEA NOT NULL,
    row_hash       BYTEA NOT NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_control_audit_tenant_cursor
    ON control_audit_logs (tenant_id, created_at DESC, id DESC);
