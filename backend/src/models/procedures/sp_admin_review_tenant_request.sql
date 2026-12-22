-- Procedure: sp_admin_review_tenant_request
-- Database: platform_control_db
-- Category: Platform Super-Admin
-- Purpose: Approve or reject a tenant_requests item (plan_subscription, plan_change, dedicated_db_upgrade, quota_increase) and update subscriptions/plan_history.

CREATE OR REPLACE PROCEDURE sp_admin_review_tenant_request(
    IN p_request_id      UUID,
    IN p_reviewer_id     UUID,
    IN p_decision        TEXT, -- 'approved' | 'rejected'
    IN p_reviewer_notes  TEXT DEFAULT NULL,
    IN p_correlation_id  TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_req RECORD;
    v_sub RECORD;
BEGIN
    IF p_decision NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Invalid decision: %. Expected approved or rejected.', p_decision;
    END IF;

    SELECT * INTO v_req
    FROM tenant_requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tenant request % not found.', p_request_id;
    END IF;

    IF v_req.status NOT IN ('queued', 'under_review') THEN
        RAISE EXCEPTION 'Tenant request % is already in status %.', p_request_id, v_req.status;
    END IF;

    UPDATE tenant_requests
    SET status         = p_decision,
        reviewer_id    = p_reviewer_id,
        reviewer_notes = p_reviewer_notes,
        resolved_at    = CASE WHEN p_decision = 'rejected' THEN NOW() ELSE resolved_at END
    WHERE id = p_request_id;

    IF p_decision = 'approved' AND v_req.request_type IN ('plan_subscription', 'plan_change') THEN
        IF v_req.requested_plan_id IS NULL THEN
            RAISE EXCEPTION 'requested_plan_id is required to approve plan request %.', p_request_id;
        END IF;

        SELECT * INTO v_sub
        FROM subscriptions
        WHERE tenant_id = v_req.tenant_id
        ORDER BY created_at DESC
        LIMIT 1
        FOR UPDATE;

        IF FOUND THEN
            INSERT INTO plan_history (tenant_id, subscription_id, from_plan_id, to_plan_id, reason, changed_by)
            VALUES (v_req.tenant_id, v_sub.id, v_sub.plan_id, v_req.requested_plan_id, p_reviewer_notes, p_reviewer_id);

            UPDATE subscriptions
            SET plan_id = v_req.requested_plan_id,
                status = 'active',
                updated_at = NOW()
            WHERE id = v_sub.id;
        ELSE
            INSERT INTO subscriptions (tenant_id, plan_id, status, billing_cycle, current_period_start, current_period_end)
            VALUES (v_req.tenant_id, v_req.requested_plan_id, 'active', 'monthly', NOW(), NOW() + INTERVAL '1 month')
            RETURNING * INTO v_sub;

            INSERT INTO plan_history (tenant_id, subscription_id, from_plan_id, to_plan_id, reason, changed_by)
            VALUES (v_req.tenant_id, v_sub.id, NULL, v_req.requested_plan_id, p_reviewer_notes, p_reviewer_id);
        END IF;

        UPDATE tenant_requests
        SET status = 'completed',
            resolved_at = NOW()
        WHERE id = p_request_id;
    END IF;

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'tenant_request',
        p_request_id,
        CASE WHEN p_decision = 'approved' THEN 'TenantRequestApproved' ELSE 'TenantRequestRejected' END,
        jsonb_build_object(
            'request_id', p_request_id,
            'tenant_id', v_req.tenant_id,
            'request_type', v_req.request_type,
            'requested_plan_id', v_req.requested_plan_id,
            'reviewer_id', p_reviewer_id
        ),
        p_correlation_id
    );
END;
$$;
