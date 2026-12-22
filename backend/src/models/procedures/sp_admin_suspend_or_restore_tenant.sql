-- Procedure: sp_admin_suspend_or_restore_tenant
-- Database: platform_control_db
-- Category: Platform Super-Admin
-- Purpose: Quarantine or reactivate a tenant organization, log in control_audit_logs, and emit Redis cache invalidation.

CREATE OR REPLACE PROCEDURE sp_admin_suspend_or_restore_tenant(
    IN p_tenant_id       UUID,
    IN p_new_status      TEXT, -- 'active' | 'suspended'
    IN p_actor_id        UUID,
    IN p_reason          TEXT DEFAULT NULL,
    IN p_correlation_id  TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_status TEXT;
BEGIN
    IF p_new_status NOT IN ('active', 'suspended') THEN
        RAISE EXCEPTION 'Invalid tenant status: %. Expected active or suspended.', p_new_status;
    END IF;

    SELECT status INTO v_old_status
    FROM tenants
    WHERE id = p_tenant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tenant % not found.', p_tenant_id;
    END IF;

    UPDATE tenants
    SET status = p_new_status,
        updated_at = NOW()
    WHERE id = p_tenant_id;

    CALL sp_audit_append_hash_chained(
        p_tenant_id,
        p_actor_id,
        'platform_super_admin',
        CASE WHEN p_new_status = 'suspended' THEN 'TENANT_SUSPENDED' ELSE 'TENANT_RESTORED' END,
        'tenants',
        p_tenant_id::text,
        jsonb_build_object('from_status', v_old_status, 'to_status', p_new_status, 'reason', p_reason),
        NULL
    );

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'tenant',
        p_tenant_id,
        'TenantRuntimeBundleInvalidated',
        jsonb_build_object('tenant_id', p_tenant_id, 'status', p_new_status),
        p_correlation_id
    );
END;
$$;
