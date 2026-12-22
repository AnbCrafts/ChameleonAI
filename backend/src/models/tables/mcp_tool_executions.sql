-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Logs every tenant webhook / MCP tool invocation, latency, and HTTP status.

CREATE TABLE IF NOT EXISTS mcp_tool_executions (
    id              BIGSERIAL PRIMARY KEY,
    tenant_id       UUID NOT NULL,
    bot_id          UUID NOT NULL,
    session_id      UUID,
    tool_id         UUID NOT NULL,
    tool_name       TEXT NOT NULL,
    status          TEXT NOT NULL CHECK (status IN ('success', 'error', 'timeout', 'pending_approval')),
    latency_ms      INTEGER NOT NULL DEFAULT 0,
    http_status     INTEGER,
    correlation_id  TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_mcp_tool_exec_bot_time
    ON mcp_tool_executions (tenant_id, bot_id, created_at DESC);

ALTER TABLE mcp_tool_executions ENABLE ROW LEVEL SECURITY;
ALTER TABLE mcp_tool_executions FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_mcp_tool_executions ON mcp_tool_executions;
CREATE POLICY tenant_isolation_mcp_tool_executions ON mcp_tool_executions
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
