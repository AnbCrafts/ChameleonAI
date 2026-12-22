-- Procedure: sp_auth_rotate_refresh_token
-- Database: platform_control_db
-- Category: Auth & Security
-- Purpose: Rotate refresh token and revoke entire token family if reuse/theft is detected.

CREATE OR REPLACE PROCEDURE sp_auth_rotate_refresh_token(
    IN p_old_token_hash  TEXT,
    IN p_new_token_hash  TEXT,
    IN p_new_expires_at  TIMESTAMPTZ,
    IN p_ip_address      INET DEFAULT NULL,
    IN p_user_agent      TEXT DEFAULT NULL,
    OUT o_user_id        UUID,
    OUT o_new_token_id   UUID,
    OUT o_reuse_detected BOOLEAN
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tok RECORD;
BEGIN
    o_reuse_detected := FALSE;

    SELECT * INTO v_tok
    FROM refresh_tokens
    WHERE token_hash = p_old_token_hash
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Refresh token not found.';
    END IF;

    -- Reuse detection: token was already rotated or revoked -> revoke whole family
    IF v_tok.revoked_at IS NOT NULL OR v_tok.replaced_by_id IS NOT NULL THEN
        UPDATE refresh_tokens
        SET revoked_at = COALESCE(revoked_at, NOW())
        WHERE family_id = v_tok.family_id;

        o_user_id        := v_tok.user_id;
        o_new_token_id   := NULL;
        o_reuse_detected := TRUE;
        RETURN;
    END IF;

    IF v_tok.expires_at < NOW() THEN
        UPDATE refresh_tokens SET revoked_at = NOW() WHERE id = v_tok.id;
        RAISE EXCEPTION 'Refresh token expired.';
    END IF;

    INSERT INTO refresh_tokens (user_id, family_id, token_hash, ip_address, user_agent, expires_at)
    VALUES (v_tok.user_id, v_tok.family_id, p_new_token_hash, p_ip_address, p_user_agent, p_new_expires_at)
    RETURNING id INTO o_new_token_id;

    UPDATE refresh_tokens
    SET replaced_by_id = o_new_token_id,
        revoked_at     = NOW()
    WHERE id = v_tok.id;

    o_user_id := v_tok.user_id;
END;
$$;
