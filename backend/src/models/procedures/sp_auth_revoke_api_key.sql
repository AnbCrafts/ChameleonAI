-- Procedure: sp_auth_revoke_api_key
-- Database: platform_control_db
-- Category: Auth & Security
-- Purpose: Revoke an org or bot API/MCP key, log in control_audit_logs, and emit gateway cache invalidation.

CREATE OR REPLACE PROCEDURE sp_auth_revoke_api_key(
    IN p_tenant_id       UUID,
    IN p_key_id          UUID,
    IN p_actor_id        UUID,
    IN p_actor_role      TEXT,
    IN p_correlation_id  TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_prefix TEXT;
BEGIN
    UPDATE api_keys
    SET revoked_at = NOW()
    WHERE id = p_key_id AND tenant_id = p_tenant_id AND revoked_at IS NULL
    RETURNING key_prefix INTO v_prefix;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active API key % not found for tenant %.', p_key_id, p_tenant_id;
    END IF;

    CALL sp_audit_append_hash_chained(
        p_tenant_id,
        p_actor_id,
        p_actor_role,
        'API_KEY_REVOKED',
        'api_keys',
        p_key_id::text,
        jsonb_build_object('key_prefix', v_prefix),
        NULL
    );

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'api_key',
        p_key_id,
        'ApiKeyRevoked',
        jsonb_build_object('tenant_id', p_tenant_id, 'key_id', p_key_id, 'key_prefix', v_prefix),
        p_correlation_id
    );
END;
$$;
