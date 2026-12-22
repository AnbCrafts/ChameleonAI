-- Procedure: sp_tenant_create_chatbot
-- Database: platform_control_db
-- Category: Tenant Portal & Bot Studio
-- Purpose: Create a new chatbot, default bot_configs, initial prompt_versions (v1), subscription_items, and BotProvisionRequested outbox event.

CREATE OR REPLACE PROCEDURE sp_tenant_create_chatbot(
    IN p_tenant_id          UUID,
    IN p_name               TEXT,
    IN p_slug               TEXT,
    IN p_visibility_mode    TEXT,
    IN p_public_widget_key  TEXT,
    IN p_allowed_origins    TEXT[],
    IN p_created_by         UUID,
    IN p_unit_price_cents   BIGINT DEFAULT 0,
    IN p_correlation_id     TEXT DEFAULT NULL,
    OUT o_bot_id            UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_prompt_id UUID;
    v_sub_id    UUID;
BEGIN
    INSERT INTO chatbots (tenant_id, name, slug, visibility_mode, public_widget_key, allowed_origins, status)
    VALUES (p_tenant_id, p_name, p_slug, p_visibility_mode, p_public_widget_key, COALESCE(p_allowed_origins, '{}'), 'provisioning')
    RETURNING id INTO o_bot_id;

    INSERT INTO prompt_versions (bot_id, tenant_id, version_number, system_prompt, change_summary, status, created_by, approved_by)
    VALUES (
        o_bot_id,
        p_tenant_id,
        1,
        'You are a helpful AI assistant. Answer questions accurately based on company documentation.',
        'Initial default prompt',
        'published',
        p_created_by,
        p_created_by
    )
    RETURNING id INTO v_prompt_id;

    INSERT INTO bot_configs (bot_id, tenant_id, active_prompt_version_id)
    VALUES (o_bot_id, p_tenant_id, v_prompt_id);

    SELECT id INTO v_sub_id
    FROM subscriptions
    WHERE tenant_id = p_tenant_id AND status IN ('trialing', 'active')
    ORDER BY created_at DESC
    LIMIT 1;

    IF FOUND AND p_unit_price_cents > 0 THEN
        INSERT INTO subscription_items (subscription_id, tenant_id, bot_id, item_type, unit_price_cents, quantity)
        VALUES (v_sub_id, p_tenant_id, o_bot_id, 'bot_license', p_unit_price_cents, 1);
    END IF;

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'chatbot',
        o_bot_id,
        'BotProvisionRequested',
        jsonb_build_object('tenant_id', p_tenant_id, 'bot_id', o_bot_id, 'slug', p_slug),
        p_correlation_id
    );
END;
$$;
