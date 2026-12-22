-- Procedure: sp_admin_onboard_tenant
-- Database: platform_control_db
-- Category: Platform Super-Admin
-- Purpose: Onboard a new tenant, assign initial tenant_owner, attach trial/plan subscription, and emit TenantProvisionRequested outbox event.

CREATE OR REPLACE PROCEDURE sp_admin_onboard_tenant(
    IN p_tenant_name     TEXT,
    IN p_slug            TEXT,
    IN p_tenancy_mode    TEXT,
    IN p_db_name         TEXT,
    IN p_billing_email   CITEXT,
    IN p_owner_user_id   UUID,
    IN p_plan_id         UUID,
    IN p_correlation_id  TEXT DEFAULT NULL,
    OUT o_tenant_id      UUID,
    OUT o_sub_id         UUID
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO tenants (name, slug, tenancy_mode, db_name, status, billing_email)
    VALUES (p_tenant_name, p_slug, p_tenancy_mode, p_db_name, 'trial', p_billing_email)
    RETURNING id INTO o_tenant_id;

    INSERT INTO tenant_memberships (tenant_id, user_id, role)
    VALUES (o_tenant_id, p_owner_user_id, 'tenant_owner');

    INSERT INTO subscriptions (tenant_id, plan_id, status, billing_cycle, current_period_start, current_period_end)
    VALUES (o_tenant_id, p_plan_id, 'trialing', 'monthly', NOW(), NOW() + INTERVAL '14 days')
    RETURNING id INTO o_sub_id;

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'tenant',
        o_tenant_id,
        'TenantProvisionRequested',
        jsonb_build_object(
            'tenant_id', o_tenant_id,
            'slug', p_slug,
            'tenancy_mode', p_tenancy_mode,
            'db_name', p_db_name,
            'plan_id', p_plan_id
        ),
        p_correlation_id
    );
END;
$$;
