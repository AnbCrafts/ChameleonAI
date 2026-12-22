-- Procedure: sp_billing_generate_invoice
-- Database: platform_control_db
-- Category: Billing, Plans & Payments
-- Purpose: Aggregate subscription_items base fees and unbilled spend_ledger overages into invoices and emit InvoiceGenerated.

CREATE OR REPLACE PROCEDURE sp_billing_generate_invoice(
    IN p_tenant_id       UUID,
    IN p_subscription_id UUID,
    IN p_period_start    TIMESTAMPTZ,
    IN p_period_end      TIMESTAMPTZ,
    IN p_tax_cents       BIGINT DEFAULT 0,
    IN p_credits_cents   BIGINT DEFAULT 0,
    IN p_correlation_id  TEXT DEFAULT NULL,
    OUT o_invoice_id     UUID,
    OUT o_invoice_number TEXT,
    OUT o_total_cents    BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_base_cents     BIGINT := 0;
    v_overage_cents  BIGINT := 0;
    v_subtotal       BIGINT := 0;
BEGIN
    SELECT COALESCE(SUM(unit_price_cents * quantity), 0)
    INTO v_base_cents
    FROM subscription_items
    WHERE subscription_id = p_subscription_id AND tenant_id = p_tenant_id;

    SELECT COALESCE(SUM(amount_cents), 0)
    INTO v_overage_cents
    FROM spend_ledger
    WHERE tenant_id = p_tenant_id
      AND entry_type IN ('token_overage', 'storage_overage')
      AND created_at >= p_period_start
      AND created_at < p_period_end;

    v_subtotal    := v_base_cents + v_overage_cents;
    o_total_cents := GREATEST(0, v_subtotal + p_tax_cents - p_credits_cents);
    o_invoice_number := 'INV-' || to_char(NOW(), 'YYYYMM') || '-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 6);

    INSERT INTO invoices (
        tenant_id, subscription_id, invoice_number, billing_period_start, billing_period_end,
        subtotal_cents, tax_cents, credits_applied_cents, total_cents, status, due_at
    )
    VALUES (
        p_tenant_id, p_subscription_id, o_invoice_number, p_period_start, p_period_end,
        v_subtotal, p_tax_cents, p_credits_cents, o_total_cents, 'open', NOW() + INTERVAL '7 days'
    )
    RETURNING id INTO o_invoice_id;

    INSERT INTO outbox_events (aggregate_type, aggregate_id, event_type, payload_jsonb, correlation_id)
    VALUES (
        'invoice',
        o_invoice_id,
        'InvoiceGenerated',
        jsonb_build_object('tenant_id', p_tenant_id, 'invoice_id', o_invoice_id, 'invoice_number', o_invoice_number, 'total_cents', o_total_cents),
        p_correlation_id
    );
END;
$$;
