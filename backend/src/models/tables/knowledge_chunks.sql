-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Structure-aware document chunks with pgvector HNSW embeddings and GIN tsvector + pg_trgm indexes.

CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE TABLE IF NOT EXISTS knowledge_chunks (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id         UUID NOT NULL,
    bot_id            UUID NOT NULL,
    file_id           UUID NOT NULL REFERENCES knowledge_files(id) ON DELETE CASCADE,
    chunk_index       INTEGER NOT NULL CHECK (chunk_index >= 0),
    page_number       INTEGER,
    section_heading   TEXT,
    content           TEXT NOT NULL,
    token_count       INTEGER NOT NULL CHECK (token_count > 0),
    visibility_scope  TEXT NOT NULL DEFAULT 'public'
                      CHECK (visibility_scope IN ('public', 'internal_only')),
    metadata_jsonb    JSONB NOT NULL DEFAULT '{}'::jsonb,
    embedding         vector(1536) NOT NULL,
    fts               tsvector GENERATED ALWAYS AS (to_tsvector('english', content)) STORED,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (file_id, chunk_index)
);

CREATE INDEX IF NOT EXISTS idx_knowledge_chunks_tenant_bot
    ON knowledge_chunks (tenant_id, bot_id, visibility_scope);

CREATE INDEX IF NOT EXISTS idx_knowledge_chunks_hnsw
    ON knowledge_chunks USING hnsw (embedding vector_cosine_ops);

CREATE INDEX IF NOT EXISTS idx_knowledge_chunks_fts
    ON knowledge_chunks USING gin (fts);

CREATE INDEX IF NOT EXISTS idx_knowledge_chunks_trgm
    ON knowledge_chunks USING gin (content gin_trgm_ops);

ALTER TABLE knowledge_chunks ENABLE ROW LEVEL SECURITY;
ALTER TABLE knowledge_chunks FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_knowledge_chunks ON knowledge_chunks;
CREATE POLICY tenant_isolation_knowledge_chunks ON knowledge_chunks
    USING (
        tenant_id = current_setting('app.tenant_id', true)::uuid
        AND (
            current_setting('app.visibility_scope', true) = 'internal_only'
            OR visibility_scope = 'public'
        )
    )
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
