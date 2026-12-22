-- Procedure: sp_tenant_accept_team_invite
-- Database: platform_control_db
-- Category: Tenant Portal & Bot Studio
-- Purpose: Validate team_invitations token & expiry, insert tenant_memberships, and mark the invite accepted.

CREATE OR REPLACE PROCEDURE sp_tenant_accept_team_invite(
    IN p_token_hash  TEXT,
    IN p_user_id     UUID,
    OUT o_tenant_id  UUID,
    OUT o_role       TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_inv RECORD;
BEGIN
    SELECT * INTO v_inv
    FROM team_invitations
    WHERE token_hash = p_token_hash
    FOR UPDATE;

    IF NOT FOUND OR v_inv.status <> 'pending' THEN
        RAISE EXCEPTION 'Invitation is invalid or no longer pending.';
    END IF;

    IF v_inv.expires_at < NOW() THEN
        UPDATE team_invitations SET status = 'expired' WHERE id = v_inv.id;
        RAISE EXCEPTION 'Invitation has expired.';
    END IF;

    INSERT INTO tenant_memberships (tenant_id, user_id, role)
    VALUES (v_inv.tenant_id, p_user_id, v_inv.role)
    ON CONFLICT (tenant_id, user_id) DO UPDATE SET role = EXCLUDED.role, updated_at = NOW();

    UPDATE team_invitations
    SET status = 'accepted'
    WHERE id = v_inv.id;

    o_tenant_id := v_inv.tenant_id;
    o_role      := v_inv.role;

    CALL sp_audit_append_hash_chained(
        v_inv.tenant_id,
        p_user_id,
        v_inv.role,
        'MEMBER_JOINED',
        'team_invitations',
        v_inv.id::text,
        jsonb_build_object('email', v_inv.email, 'role', v_inv.role),
        NULL
    );
END;
$$;
