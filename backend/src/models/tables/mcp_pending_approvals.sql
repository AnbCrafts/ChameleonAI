-- Database: platform_control_db
-- Human-in-the-loop pause queue for high-risk MCP webhook tool executions.

CREATE TABLE IF NOT EXISTS mcp_pending_approvals (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id           UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    bot_id              UUID NOT NULL REFERENCES chatbots(id) ON DELETE CASCADE,
    tool_id             UUID NOT NULL REFERENCES tenant_mcp_tools(id) ON DELETE CASCADE,
    session_id          UUID NOT NULL,
    arguments_jsonb     JSONB NOT NULL DEFAULT '{}'::jsonb,
    triggering_message  TEXT NOT NULL,
    status              TEXT NOT NULL DEFAULT 'pending'
                        CHECK (status IN ('pending', 'approved', 'rejected', 'expired', 'executed')),
    idempotency_key     TEXT UNIQUE,
    decided_by          UUID REFERENCES users(id) ON DELETE SET NULL,
    decision_reason     TEXT,
    expires_at          TIMESTAMPTZ NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    decided_at          TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_mcp_approvals_tenant_pending
    ON mcp_pending_approvals (tenant_id, status, created_at DESC);
