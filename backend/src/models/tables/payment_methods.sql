-- Database: platform_control_db
-- Tokenized payment methods (cards/UPI/bank) per tenant. Raw card numbers are never stored.

CREATE TABLE IF NOT EXISTS payment_methods (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    provider        TEXT NOT NULL CHECK (provider IN ('stripe', 'razorpay')),
    external_pm_id  TEXT NOT NULL,
    brand           TEXT,
    last4           CHAR(4),
    exp_month       SMALLINT CHECK (exp_month IS NULL OR exp_month BETWEEN 1 AND 12),
    exp_year        SMALLINT CHECK (exp_year IS NULL OR exp_year >= 2024),
    is_default      BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_payment_methods_tenant ON payment_methods (tenant_id);
