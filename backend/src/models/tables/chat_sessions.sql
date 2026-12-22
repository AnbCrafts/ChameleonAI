-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- End-user conversation threads across Widget, Hosted URL, API, and MCP.

CREATE TABLE IF NOT EXISTS chat_sessions (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         UUID NOT NULL,
    bot_id            UUID NOT NULL,
    channel           TEXT NOT NULL CHECK (channel IN ('widget', 'hosted_url', 'api', 'mcp')),
    end_user_ref      TEXT,
    visibility_scope  TEXT NOT NULL DEFAULT 'public'
                      CHECK (visibility_scope IN ('public', 'internal_only')),
    rolling_summary   TEXT,
    message_count     INTEGER NOT NULL DEFAULT 0,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_active_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_sessions_lookup
    ON chat_sessions (tenant_id, bot_id, last_active_at DESC)
    INCLUDE (channel, message_count);

ALTER TABLE chat_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_sessions FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_chat_sessions ON chat_sessions;
CREATE POLICY tenant_isolation_chat_sessions ON chat_sessions
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
