-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Monthly RANGE-partitioned chat messages with prompt/chunk provenance and token/TTFT metrics.

CREATE TABLE IF NOT EXISTS chat_messages (
    id                       UUID NOT NULL DEFAULT gen_random_uuid(),
    tenant_id                UUID NOT NULL,
    bot_id                   UUID NOT NULL,
    session_id               UUID NOT NULL,
    role                     TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'tool')),
    content                  TEXT NOT NULL,
    structured_payload_jsonb JSONB,
    prompt_version_id        UUID,
    retrieved_chunk_ids      UUID[] NOT NULL DEFAULT '{}',
    input_tokens             INTEGER NOT NULL DEFAULT 0,
    output_tokens            INTEGER NOT NULL DEFAULT 0,
    ttft_ms                  INTEGER,
    model_used               TEXT,
    created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE INDEX IF NOT EXISTS idx_chat_messages_session_time
    ON chat_messages (tenant_id, session_id, created_at ASC);

CREATE INDEX IF NOT EXISTS idx_chat_messages_created_brin
    ON chat_messages USING brin (created_at);

ALTER TABLE chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_messages FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_chat_messages ON chat_messages;
CREATE POLICY tenant_isolation_chat_messages ON chat_messages
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
