-- Procedure: sp_security_log_blocked_attempt
-- Database: platform_control_db
-- Category: Auth & Security
-- Purpose: Record blocked widget spoofing, invalid Origin, or rate-limit violations into security_blocked_attempts.

CREATE OR REPLACE PROCEDURE sp_security_log_blocked_attempt(
    IN p_tenant_id       UUID,
    IN p_bot_id          UUID,
    IN p_attempt_type    TEXT,
    IN p_origin          TEXT,
    IN p_ip_address      INET,
    IN p_user_agent      TEXT DEFAULT NULL,
    IN p_correlation_id  TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO security_blocked_attempts (
        tenant_id, bot_id, attempt_type, origin, ip_address, user_agent, correlation_id
    )
    VALUES (
        p_tenant_id, p_bot_id, p_attempt_type, p_origin, p_ip_address, p_user_agent, p_correlation_id
    );
END;
$$;
