-- Database: platform_control_db
-- Outgoing tenant requests reviewed in the Super-Admin Panel (plans, DB upgrades, quotas, DNS/SSL, GDPR, support).

CREATE TABLE IF NOT EXISTS tenant_requests (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id          UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    bot_id             UUID REFERENCES chatbots(id) ON DELETE SET NULL,
    requested_plan_id  UUID REFERENCES plans(id) ON DELETE SET NULL,
    request_type       TEXT NOT NULL
                       CHECK (request_type IN (
                           'plan_subscription',
                           'plan_change',
                           'dedicated_db_upgrade',
                           'quota_increase',
                           'custom_domain_ssl',
                           'data_export',
                           'support_ticket'
                       )),
    status             TEXT NOT NULL DEFAULT 'queued'
                       CHECK (status IN ('queued', 'under_review', 'approved', 'provisioning', 'completed', 'rejected')),
    payload_jsonb      JSONB NOT NULL DEFAULT '{}'::jsonb,
    submitted_by       UUID REFERENCES users(id) ON DELETE SET NULL,
    reviewer_id        UUID REFERENCES users(id) ON DELETE SET NULL,
    reviewer_notes     TEXT,
    correlation_id     TEXT,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at        TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_tenant_requests_tenant_status
    ON tenant_requests (tenant_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tenant_requests_admin_queue
    ON tenant_requests (status, created_at ASC)
    WHERE status IN ('queued', 'under_review', 'provisioning');
