-- Database: platform_control_db
-- Logs blocked widget spoofing, bad Origin headers, and rate-limit violations.

CREATE TABLE IF NOT EXISTS security_blocked_attempts (
    id              BIGSERIAL PRIMARY KEY,
    tenant_id       UUID REFERENCES tenants(id) ON DELETE SET NULL,
    bot_id          UUID,
    attempt_type    TEXT NOT NULL
                    CHECK (attempt_type IN ('invalid_origin', 'invalid_widget_key', 'rate_limit', 'invalid_jwt')),
    origin          TEXT,
    ip_address      INET NOT NULL,
    user_agent      TEXT,
    correlation_id  TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_security_blocked_tenant_time
    ON security_blocked_attempts (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_blocked_ip_time
    ON security_blocked_attempts (ip_address, created_at DESC);
