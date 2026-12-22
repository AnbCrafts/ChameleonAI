-- Procedure: sp_audit_append_hash_chained
-- Database: platform_control_db & shared_data_plane_db / db_t_<ulid>
-- Category: Audit & Reliability
-- Purpose: Acquire per-tenant advisory lock, fetch prev_hash, compute pgcrypto SHA-256 row_hash, and append to control_audit_logs / audit_logs.

CREATE OR REPLACE PROCEDURE sp_audit_append_hash_chained(
    IN p_tenant_id      UUID,
    IN p_actor_id       UUID,
    IN p_actor_role     TEXT,
    IN p_action         TEXT,
    IN p_resource_type  TEXT,
    IN p_resource_id    TEXT,
    IN p_payload_jsonb  JSONB,
    IN p_ip_address     INET DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_prev_hash  BYTEA;
    v_row_hash   BYTEA;
    v_ts         TIMESTAMPTZ := NOW();
BEGIN
    -- Serialize chain appends per tenant within this transaction
    PERFORM pg_advisory_xact_lock(hashtext(COALESCE(p_tenant_id::text, 'platform')));

    SELECT row_hash INTO v_prev_hash
    FROM control_audit_logs
    WHERE tenant_id IS NOT DISTINCT FROM p_tenant_id
    ORDER BY created_at DESC, id DESC
    LIMIT 1;

    v_prev_hash := COALESCE(v_prev_hash, decode('00', 'hex'));
    v_row_hash  := digest(
        v_prev_hash
        || convert_to(
            COALESCE(p_tenant_id::text, '') || '|' ||
            COALESCE(p_actor_id::text, '') || '|' ||
            p_action || '|' ||
            p_resource_type || '|' ||
            COALESCE(p_resource_id, '') || '|' ||
            COALESCE(p_payload_jsonb::text, '{}') || '|' ||
            v_ts::text,
            'UTF8'
        ),
        'sha256'
    );

    INSERT INTO control_audit_logs (
        tenant_id, actor_id, actor_role, action, resource_type, resource_id, payload_jsonb, ip_address, prev_hash, row_hash, created_at
    )
    VALUES (
        p_tenant_id, p_actor_id, p_actor_role, p_action, p_resource_type, p_resource_id, COALESCE(p_payload_jsonb, '{}'::jsonb), p_ip_address, v_prev_hash, v_row_hash, v_ts
    );
END;
$$;
