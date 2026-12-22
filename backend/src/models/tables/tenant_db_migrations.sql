-- Database: platform_control_db
-- Tracks rolling schema migrations across dedicated Enterprise db_t_<ulid> databases.

CREATE TABLE IF NOT EXISTS tenant_db_migrations (
    id              BIGSERIAL PRIMARY KEY,
    tenant_id       UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    db_name         TEXT NOT NULL,
    target_version  INTEGER NOT NULL,
    status          TEXT NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'running', 'succeeded', 'failed')),
    error_message   TEXT,
    started_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at     TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_tenant_db_migrations_tenant
    ON tenant_db_migrations (tenant_id, target_version DESC);
