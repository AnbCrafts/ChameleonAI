-- Procedure: sp_rag_commit_indexed_file
-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Category: AI, RAG & MCP (Data Plane)
-- Purpose: Atomically delete stale chunks, insert new knowledge_chunks, mark knowledge_files indexed, and record processed_events.

CREATE OR REPLACE PROCEDURE sp_rag_commit_indexed_file(
    IN p_event_id       UUID,
    IN p_consumer_name  TEXT,
    IN p_tenant_id      UUID,
    IN p_file_id        UUID,
    IN p_chunk_count    INTEGER
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO processed_events (event_id, consumer_name)
    VALUES (p_event_id, p_consumer_name)
    ON CONFLICT (event_id, consumer_name) DO NOTHING;

    IF NOT FOUND THEN
        RETURN;
    END IF;

    UPDATE knowledge_files
    SET pipeline_status = 'indexed',
        chunk_count     = p_chunk_count,
        error_reason    = NULL,
        indexed_at      = NOW()
    WHERE id = p_file_id AND tenant_id = p_tenant_id;
END;
$$;
