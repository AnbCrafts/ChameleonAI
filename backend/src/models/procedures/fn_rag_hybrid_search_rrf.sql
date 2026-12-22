-- Function: fn_rag_hybrid_search_rrf
-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Category: AI, RAG & MCP (Data Plane)
-- Purpose: Execute single-SQL Hybrid RAG search combining pgvector HNSW, GIN tsvector, and pg_trgm via Reciprocal Rank Fusion (RRF).

CREATE OR REPLACE FUNCTION fn_rag_hybrid_search_rrf(
    p_bot_id           UUID,
    p_query_text       TEXT,
    p_query_embedding  vector(1536),
    p_top_k            INTEGER DEFAULT 5,
    p_file_id          UUID DEFAULT NULL,
    p_rrf_k            INTEGER DEFAULT 60
)
RETURNS TABLE (
    chunk_id         UUID,
    file_id          UUID,
    page_number      INTEGER,
    section_heading  TEXT,
    content          TEXT,
    metadata_jsonb   JSONB,
    rrf_score        DOUBLE PRECISION
)
LANGUAGE sql
STABLE
AS $$
    WITH vector_candidates AS (
        SELECT
            kc.id,
            ROW_NUMBER() OVER (ORDER BY kc.embedding <=> p_query_embedding ASC) AS rank_vec
        FROM knowledge_chunks kc
        WHERE kc.bot_id = p_bot_id
          AND (p_file_id IS NULL OR kc.file_id = p_file_id)
        ORDER BY kc.embedding <=> p_query_embedding ASC
        LIMIT 40
    ),
    lexical_candidates AS (
        SELECT
            kc.id,
            ROW_NUMBER() OVER (
                ORDER BY (
                    ts_rank_cd(kc.fts, websearch_to_tsquery('english', p_query_text))
                    + similarity(kc.content, p_query_text) * 0.5
                ) DESC
            ) AS rank_fts
        FROM knowledge_chunks kc
        WHERE kc.bot_id = p_bot_id
          AND (p_file_id IS NULL OR kc.file_id = p_file_id)
          AND (
              kc.fts @@ websearch_to_tsquery('english', p_query_text)
              OR kc.content % p_query_text
          )
        LIMIT 40
    ),
    combined AS (
        SELECT
            COALESCE(v.id, l.id) AS id,
            COALESCE(1.0 / (p_rrf_k + v.rank_vec), 0.0)
            + COALESCE(1.0 / (p_rrf_k + l.rank_fts), 0.0) AS rrf_score
        FROM vector_candidates v
        FULL OUTER JOIN lexical_candidates l ON v.id = l.id
    )
    SELECT
        kc.id AS chunk_id,
        kc.file_id,
        kc.page_number,
        kc.section_heading,
        kc.content,
        kc.metadata_jsonb,
        c.rrf_score
    FROM combined c
    JOIN knowledge_chunks kc ON kc.id = c.id
    ORDER BY c.rrf_score DESC
    LIMIT p_top_k;
$$;
