-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Tracks grounding confidence, fallback triggers, CSAT ratings, and Knowledge Gap queries.

CREATE TABLE IF NOT EXISTS rag_evaluations (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id           UUID NOT NULL,
    bot_id              UUID NOT NULL,
    session_id          UUID NOT NULL,
    message_id          UUID NOT NULL,
    user_query          TEXT NOT NULL,
    top_rrf_score       REAL,
    is_grounded         BOOLEAN NOT NULL DEFAULT FALSE,
    fallback_triggered  BOOLEAN NOT NULL DEFAULT FALSE,
    user_rating         SMALLINT CHECK (user_rating IS NULL OR user_rating IN (-1, 1)),
    feedback_comment    TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_rag_evaluations_gaps
    ON rag_evaluations (tenant_id, bot_id, created_at DESC)
    WHERE fallback_triggered = TRUE OR user_rating = -1;

ALTER TABLE rag_evaluations ENABLE ROW LEVEL SECURITY;
ALTER TABLE rag_evaluations FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_rag_evaluations ON rag_evaluations;
CREATE POLICY tenant_isolation_rag_evaluations ON rag_evaluations
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
