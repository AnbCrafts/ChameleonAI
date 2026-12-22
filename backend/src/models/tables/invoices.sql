-- Database: platform_control_db
-- Monthly/cycle billing statements and PDF storage keys.

CREATE TABLE IF NOT EXISTS invoices (
    id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id              UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    subscription_id        UUID NOT NULL REFERENCES subscriptions(id) ON DELETE RESTRICT,
    invoice_number         TEXT NOT NULL UNIQUE,
    billing_period_start   TIMESTAMPTZ NOT NULL,
    billing_period_end     TIMESTAMPTZ NOT NULL,
    subtotal_cents         BIGINT NOT NULL CHECK (subtotal_cents >= 0),
    tax_cents              BIGINT NOT NULL DEFAULT 0 CHECK (tax_cents >= 0),
    credits_applied_cents  BIGINT NOT NULL DEFAULT 0 CHECK (credits_applied_cents >= 0),
    total_cents            BIGINT NOT NULL CHECK (total_cents >= 0),
    status                 TEXT NOT NULL DEFAULT 'open'
                           CHECK (status IN ('draft', 'open', 'paid', 'past_due', 'failed', 'refunded')),
    pdf_storage_key        TEXT,
    due_at                 TIMESTAMPTZ,
    paid_at                TIMESTAMPTZ,
    created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_invoices_tenant_created
    ON invoices (tenant_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_invoices_status ON invoices (status);
