-- Procedure: sp_billing_record_payment_tx
-- Database: platform_control_db
-- Category: Billing, Plans & Payments
-- Purpose: Reconcile payment gateway webhooks into payment_transactions, update invoices.status, and settle spend_ledger.

CREATE OR REPLACE PROCEDURE sp_billing_record_payment_tx(
    IN p_invoice_id         UUID,
    IN p_tenant_id          UUID,
    IN p_payment_method_id  UUID,
    IN p_amount_cents       BIGINT,
    IN p_currency           CHAR(3),
    IN p_tx_status          TEXT, -- 'succeeded' | 'failed' | 'refunded'
    IN p_gateway_tx_id      TEXT,
    IN p_failure_reason     TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO payment_transactions (
        invoice_id, tenant_id, payment_method_id, amount_cents, currency, status, gateway_tx_id, failure_reason
    )
    VALUES (
        p_invoice_id, p_tenant_id, p_payment_method_id, p_amount_cents, p_currency, p_tx_status, p_gateway_tx_id, p_failure_reason
    )
    ON CONFLICT (gateway_tx_id) DO NOTHING;

    IF p_tx_status = 'succeeded' THEN
        UPDATE invoices
        SET status  = 'paid',
            paid_at = NOW()
        WHERE id = p_invoice_id AND tenant_id = p_tenant_id;

        INSERT INTO spend_ledger (tenant_id, entry_type, amount_cents, idempotency_key, reference_id)
        VALUES (p_tenant_id, 'invoice_settlement', -p_amount_cents, 'tx_' || p_gateway_tx_id, p_invoice_id::text)
        ON CONFLICT (idempotency_key) DO NOTHING;
    ELSIF p_tx_status = 'failed' THEN
        UPDATE invoices
        SET status = 'past_due'
        WHERE id = p_invoice_id AND tenant_id = p_tenant_id AND status = 'open';
    ELSIF p_tx_status = 'refunded' THEN
        UPDATE invoices
        SET status = 'refunded'
        WHERE id = p_invoice_id AND tenant_id = p_tenant_id;
    END IF;
END;
$$;
