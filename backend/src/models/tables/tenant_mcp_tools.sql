-- Database: platform_control_db
-- External company backend webhooks registered as per-bot MCP tools.

CREATE TABLE IF NOT EXISTS tenant_mcp_tools (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id               UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    bot_id                  UUID NOT NULL REFERENCES chatbots(id) ON DELETE CASCADE,
    name                    TEXT NOT NULL CHECK (name ~ '^[a-z][a-z0-9_]{1,62}$'),
    description             TEXT NOT NULL,
    endpoint_url            TEXT NOT NULL,
    http_method             TEXT NOT NULL DEFAULT 'POST' CHECK (http_method IN ('GET', 'POST', 'PUT')),
    input_schema_jsonb      JSONB NOT NULL DEFAULT '{}'::jsonb,
    headers_enc             TEXT,
    hmac_secret_enc         TEXT,
    timeout_ms              INTEGER NOT NULL DEFAULT 3000 CHECK (timeout_ms BETWEEN 500 AND 15000),
    access_mode             TEXT NOT NULL DEFAULT 'read_only'
                            CHECK (access_mode IN ('read_only', 'requires_user_confirmation')),
    requires_human_approval BOOLEAN NOT NULL DEFAULT FALSE,
    is_enabled              BOOLEAN NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (bot_id, name)
);

CREATE INDEX IF NOT EXISTS idx_tenant_mcp_tools_bot_enabled
    ON tenant_mcp_tools (bot_id)
    WHERE is_enabled = TRUE;
