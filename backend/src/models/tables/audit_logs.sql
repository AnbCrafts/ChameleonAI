-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Monthly RANGE-partitioned, tamper-evident hash-chained audit log for chat provenance & knowledge actions.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS audit_logs (
    id                BIGSERIAL,
    tenant_id         UUID NOT NULL,
    bot_id            UUID,
    actor_id          UUID,
    actor_type        TEXT NOT NULL CHECK (actor_type IN ('admin', 'end_user', 'system', 'mcp_client')),
    action            TEXT NOT NULL,
    resource_type     TEXT NOT NULL,
    resource_id       TEXT,
    provenance_jsonb  JSONB NOT NULL DEFAULT '{}'::jsonb,
    prev_hash         BYTEA NOT NULL,
    row_hash          BYTEA NOT NULL,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE INDEX IF NOT EXISTS idx_audit_logs_tenant_cursor
    ON audit_logs (tenant_id, created_at DESC, id DESC);

ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_audit_logs ON audit_logs;
CREATE POLICY tenant_isolation_audit_logs ON audit_logs
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
