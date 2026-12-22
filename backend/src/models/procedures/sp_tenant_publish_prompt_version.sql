-- Procedure: sp_tenant_publish_prompt_version
-- Database: platform_control_db
-- Category: Tenant Portal & Bot Studio
-- Purpose: Save and publish a new immutable prompt_versions row, update bot_configs.active_prompt_version_id, and log in control_audit_logs.

CREATE OR REPLACE PROCEDURE sp_tenant_publish_prompt_version(
    IN p_tenant_id         UUID,
    IN p_bot_id            UUID,
    IN p_system_prompt     TEXT,
    IN p_variables_jsonb   JSONB,
    IN p_guardrails_jsonb  JSONB,
    IN p_change_summary    TEXT,
    IN p_actor_id          UUID,
    IN p_actor_role        TEXT,
    IN p_correlation_id    TEXT DEFAULT NULL,
    OUT o_version_id       UUID,
    OUT o_version_number   INTEGER
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM 1 FROM chatbots WHERE id = p_bot_id AND tenant_id = p_tenant_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Chatbot % not found for tenant %.', p_bot_id, p_tenant_id;
    END IF;

    SELECT COALESCE(MAX(version_number), 0) + 1
    INTO o_version_number
    FROM prompt_versions
    WHERE bot_id = p_bot_id;

    INSERT INTO prompt_versions (
        bot_id, tenant_id, version_number, system_prompt, variables_jsonb,
        guardrails_jsonb, change_summary, status, created_by, approved_by
    )
    VALUES (
        p_bot_id, p_tenant_id, o_version_number, p_system_prompt, COALESCE(p_variables_jsonb, '{}'::jsonb),
        COALESCE(p_guardrails_jsonb, '{}'::jsonb), p_change_summary, 'published', p_actor_id, p_actor_id
    )
    RETURNING id INTO o_version_id;

    UPDATE bot_configs
    SET active_prompt_version_id = o_version_id,
        guardrails_jsonb         = COALESCE(p_guardrails_jsonb, guardrails_jsonb),
        updated_at               = NOW()
    WHERE bot_id = p_bot_id AND tenant_id = p_tenant_id;

    CALL sp_audit_append_hash_chained(
        p_tenant_id,
        p_actor_id,
        p_actor_role,
        'PROMPT_PUBLISHED',
        'prompt_versions',
        o_version_id::text,
        jsonb_build_object('bot_id', p_bot_id, 'version_number', o_version_number, 'summary', p_change_summary),
        NULL
    );

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'chatbot',
        p_bot_id,
        'BotConfigUpdated',
        jsonb_build_object('tenant_id', p_tenant_id, 'bot_id', p_bot_id, 'prompt_version_id', o_version_id),
        p_correlation_id
    );
END;
$$;
