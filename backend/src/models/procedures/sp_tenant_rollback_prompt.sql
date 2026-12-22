-- Procedure: sp_tenant_rollback_prompt
-- Database: platform_control_db
-- Category: Tenant Portal & Bot Studio
-- Purpose: Roll back bot_configs.active_prompt_version_id to a target prompt_versions row and log the rollback in control_audit_logs.

CREATE OR REPLACE PROCEDURE sp_tenant_rollback_prompt(
    IN p_tenant_id          UUID,
    IN p_bot_id             UUID,
    IN p_target_version_id  UUID,
    IN p_actor_id           UUID,
    IN p_actor_role         TEXT,
    IN p_correlation_id     TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ver RECORD;
BEGIN
    SELECT * INTO v_ver
    FROM prompt_versions
    WHERE id = p_target_version_id AND bot_id = p_bot_id AND tenant_id = p_tenant_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Target prompt version % not found for bot %.', p_target_version_id, p_bot_id;
    END IF;

    UPDATE bot_configs
    SET active_prompt_version_id = p_target_version_id,
        guardrails_jsonb         = v_ver.guardrails_jsonb,
        updated_at               = NOW()
    WHERE bot_id = p_bot_id AND tenant_id = p_tenant_id;

    CALL sp_audit_append_hash_chained(
        p_tenant_id,
        p_actor_id,
        p_actor_role,
        'PROMPT_ROLLED_BACK',
        'prompt_versions',
        p_target_version_id::text,
        jsonb_build_object('bot_id', p_bot_id, 'restored_version', v_ver.version_number),
        NULL
    );

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'chatbot',
        p_bot_id,
        'BotConfigUpdated',
        jsonb_build_object('tenant_id', p_tenant_id, 'bot_id', p_bot_id, 'prompt_version_id', p_target_version_id),
        p_correlation_id
    );
END;
$$;
