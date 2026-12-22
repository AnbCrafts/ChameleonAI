-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Uploaded company knowledge sources, SHA-256 deduplication, visibility scope, and RAG pipeline status.

CREATE TABLE IF NOT EXISTS knowledge_files (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         UUID NOT NULL,
    bot_id            UUID NOT NULL,
    file_name         TEXT NOT NULL,
    source_type       TEXT NOT NULL CHECK (source_type IN ('pdf', 'docx', 'md', 'txt', 'url', 'faq')),
    mime_type         TEXT NOT NULL,
    file_size_bytes   BIGINT NOT NULL CHECK (file_size_bytes >= 0),
    storage_key       TEXT NOT NULL,
    sha256_checksum   CHAR(64) NOT NULL,
    visibility_scope  TEXT NOT NULL DEFAULT 'public'
                      CHECK (visibility_scope IN ('public', 'internal_only')),
    pipeline_status   TEXT NOT NULL DEFAULT 'uploading'
                      CHECK (pipeline_status IN ('uploading', 'queued', 'parsing', 'chunking', 'embedding', 'indexed', 'failed')),
    error_reason      TEXT,
    chunk_count       INTEGER NOT NULL DEFAULT 0,
    uploaded_by       UUID,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    indexed_at        TIMESTAMPTZ,
    deleted_at        TIMESTAMPTZ
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_knowledge_files_dedup
    ON knowledge_files (tenant_id, bot_id, sha256_checksum)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_knowledge_files_bot_status
    ON knowledge_files (tenant_id, bot_id, pipeline_status)
    WHERE deleted_at IS NULL;

ALTER TABLE knowledge_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE knowledge_files FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_knowledge_files ON knowledge_files;
CREATE POLICY tenant_isolation_knowledge_files ON knowledge_files
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
