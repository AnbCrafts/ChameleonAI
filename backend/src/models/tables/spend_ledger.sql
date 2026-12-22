-- Database: platform_control_db
-- Append-only financial & metered usage ledger (powers Total Money Spent & Cost by Chatbot).

CREATE TABLE IF NOT EXISTS spend_ledger (
    id                   BIGSERIAL PRIMARY KEY,
    tenant_id            UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    bot_id               UUID REFERENCES chatbots(id) ON DELETE SET NULL,
    entry_type           TEXT NOT NULL
                         CHECK (entry_type IN (
                             'base_fee',
                             'token_overage',
                             'storage_overage',
                             'credit_grant',
                             'invoice_settlement'
                         )),
    amount_cents         BIGINT NOT NULL,
    tokens_delta         BIGINT NOT NULL DEFAULT 0,
    storage_bytes_delta  BIGINT NOT NULL DEFAULT 0,
    idempotency_key      TEXT UNIQUE,
    reference_id         TEXT,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_spend_ledger_tenant_time
    ON spend_ledger (tenant_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_spend_ledger_bot_time
    ON spend_ledger (bot_id, created_at DESC)
    WHERE bot_id IS NOT NULL;
