-- Procedure: sp_chat_append_turn
-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Category: AI, RAG & MCP (Data Plane)
-- Purpose: Insert user & assistant chat_messages, update chat_sessions, insert rag_evaluations, and upsert daily_bot_metrics.

CREATE OR REPLACE PROCEDURE sp_chat_append_turn(
    IN p_tenant_id            UUID,
    IN p_bot_id               UUID,
    IN p_session_id           UUID,
    IN p_channel              TEXT,
    IN p_user_query           TEXT,
    IN p_assistant_reply      TEXT,
    IN p_structured_payload   JSONB,
    IN p_prompt_version_id    UUID,
    IN p_retrieved_chunk_ids  UUID[],
    IN p_input_tokens         INTEGER,
    IN p_output_tokens        INTEGER,
    IN p_ttft_ms              INTEGER,
    IN p_model_used           TEXT,
    IN p_top_rrf_score        REAL,
    IN p_is_grounded          BOOLEAN,
    IN p_fallback_triggered   BOOLEAN,
    OUT o_assistant_msg_id    UUID
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO chat_messages (
        tenant_id, bot_id, session_id, role, content, input_tokens
    )
    VALUES (
        p_tenant_id, p_bot_id, p_session_id, 'user', p_user_query, p_input_tokens
    );

    INSERT INTO chat_messages (
        tenant_id, bot_id, session_id, role, content, structured_payload_jsonb,
        prompt_version_id, retrieved_chunk_ids, output_tokens, ttft_ms, model_used
    )
    VALUES (
        p_tenant_id, p_bot_id, p_session_id, 'assistant', p_assistant_reply, p_structured_payload,
        p_prompt_version_id, COALESCE(p_retrieved_chunk_ids, '{}'), p_output_tokens, p_ttft_ms, p_model_used
    )
    RETURNING id INTO o_assistant_msg_id;

    UPDATE chat_sessions
    SET message_count  = message_count + 2,
        last_active_at = NOW()
    WHERE id = p_session_id AND tenant_id = p_tenant_id;

    INSERT INTO rag_evaluations (
        tenant_id, bot_id, session_id, message_id, user_query, top_rrf_score, is_grounded, fallback_triggered
    )
    VALUES (
        p_tenant_id, p_bot_id, p_session_id, o_assistant_msg_id, p_user_query, p_top_rrf_score, p_is_grounded, p_fallback_triggered
    );

    INSERT INTO daily_bot_metrics (
        metric_date, tenant_id, bot_id, channel, messages_count, grounded_count,
        fallback_count, avg_ttft_ms, total_input_tokens, total_output_tokens
    )
    VALUES (
        CURRENT_DATE, p_tenant_id, p_bot_id, p_channel, 2,
        CASE WHEN p_is_grounded THEN 1 ELSE 0 END,
        CASE WHEN p_fallback_triggered THEN 1 ELSE 0 END,
        COALESCE(p_ttft_ms, 0),
        p_input_tokens,
        p_output_tokens
    )
    ON CONFLICT (metric_date, tenant_id, bot_id, channel) DO UPDATE SET
        messages_count      = daily_bot_metrics.messages_count + 2,
        grounded_count      = daily_bot_metrics.grounded_count + EXCLUDED.grounded_count,
        fallback_count      = daily_bot_metrics.fallback_count + EXCLUDED.fallback_count,
        avg_ttft_ms         = (daily_bot_metrics.avg_ttft_ms + EXCLUDED.avg_ttft_ms) / 2,
        total_input_tokens  = daily_bot_metrics.total_input_tokens + EXCLUDED.total_input_tokens,
        total_output_tokens = daily_bot_metrics.total_output_tokens + EXCLUDED.total_output_tokens;
END;
$$;
