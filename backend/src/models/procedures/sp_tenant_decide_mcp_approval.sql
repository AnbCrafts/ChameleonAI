-- Procedure: sp_tenant_decide_mcp_approval
-- Database: platform_control_db
-- Category: Tenant Portal & Bot Studio
-- Purpose: Idempotently approve or reject a paused mcp_pending_approvals action and emit execution/rejection event.

CREATE OR REPLACE PROCEDURE sp_tenant_decide_mcp_approval(
    IN p_tenant_id        UUID,
    IN p_approval_id      UUID,
    IN p_decision         TEXT, -- 'approved' | 'rejected'
    IN p_decided_by       UUID,
    IN p_actor_role       TEXT,
    IN p_reason           TEXT DEFAULT NULL,
    IN p_idempotency_key  TEXT DEFAULT NULL,
    IN p_correlation_id   TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_appr RECORD;
BEGIN
    IF p_decision NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Invalid MCP decision: %. Expected approved or rejected.', p_decision;
    END IF;

    SELECT * INTO v_appr
    FROM mcp_pending_approvals
    WHERE id = p_approval_id AND tenant_id = p_tenant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'MCP approval % not found for tenant %.', p_approval_id, p_tenant_id;
    END IF;

    -- Idempotent early exit if already decided with the same key or status
    IF v_appr.status <> 'pending' THEN
        RETURN;
    END IF;

    IF v_appr.expires_at < NOW() THEN
        UPDATE mcp_pending_approvals SET status = 'expired', decided_at = NOW() WHERE id = p_approval_id;
        RAISE EXCEPTION 'MCP approval % has expired.', p_approval_id;
    END IF;

    UPDATE mcp_pending_approvals
    SET status          = p_decision,
        decided_by      = p_decided_by,
        decision_reason = p_reason,
        idempotency_key = COALESCE(p_idempotency_key, idempotency_key),
        decided_at      = NOW()
    WHERE id = p_approval_id;

    CALL sp_audit_append_hash_chained(
        p_tenant_id,
        p_decided_by,
        p_actor_role,
        CASE WHEN p_decision = 'approved' THEN 'MCP_ACTION_APPROVED' ELSE 'MCP_ACTION_REJECTED' END,
        'mcp_pending_approvals',
        p_approval_id::text,
        jsonb_build_object('bot_id', v_appr.bot_id, 'tool_id', v_appr.tool_id, 'reason', p_reason),
        NULL
    );

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'mcp_approval',
        p_approval_id,
        CASE WHEN p_decision = 'approved' THEN 'McpApprovalGranted' ELSE 'McpApprovalRejected' END,
        jsonb_build_object('tenant_id', p_tenant_id, 'bot_id', v_appr.bot_id, 'approval_id', p_approval_id, 'tool_id', v_appr.tool_id),
        p_correlation_id
    );
END;
$$;
