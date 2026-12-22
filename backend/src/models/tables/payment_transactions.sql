-- Database: platform_control_db
-- Individual payment attempts, retries, and refunds linked to invoices.

CREATE TABLE IF NOT EXISTS payment_transactions (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id         UUID NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
    tenant_id          UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    payment_method_id  UUID REFERENCES payment_methods(id) ON DELETE SET NULL,
    amount_cents       BIGINT NOT NULL CHECK (amount_cents >= 0),
    currency           CHAR(3) NOT NULL DEFAULT 'USD',
    status             TEXT NOT NULL
                       CHECK (status IN ('pending', 'succeeded', 'failed', 'refunded')),
    gateway_tx_id      TEXT UNIQUE,
    failure_reason     TEXT,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_payment_tx_invoice ON payment_transactions (invoice_id);
CREATE INDEX IF NOT EXISTS idx_payment_tx_tenant_time
    ON payment_transactions (tenant_id, created_at DESC);
