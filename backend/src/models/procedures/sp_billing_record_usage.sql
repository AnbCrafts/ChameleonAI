-- Procedure: sp_billing_record_usage
-- Database: platform_control_db
-- Category: Billing, Plans & Payments
-- Purpose: Idempotently meter token/storage overages into spend_ledger and check monthly_spend_cap_cents thresholds.

CREATE OR REPLACE PROCEDURE sp_billing_record_usage(
    IN p_tenant_id            UUID,
    IN p_bot_id               UUID,
    IN p_entry_type           TEXT, -- 'token_overage' | 'storage_overage'
    IN p_amount_cents         BIGINT,
    IN p_tokens_delta         BIGINT DEFAULT 0,
    IN p_storage_bytes_delta  BIGINT DEFAULT 0,
    IN p_idempotency_key      TEXT DEFAULT NULL,
    IN p_reference_id         TEXT DEFAULT NULL,
    OUT o_cap_percent         NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cap_cents     BIGINT;
    v_cycle_spend   BIGINT;
BEGIN
    INSERT INTO spend_ledger (
        tenant_id, bot_id, entry_type, amount_cents, tokens_delta, storage_bytes_delta, idempotency_key, reference_id
    )
    VALUES (
        p_tenant_id, p_bot_id, p_entry_type, p_amount_cents, p_tokens_delta, p_storage_bytes_delta, p_idempotency_key, p_reference_id
    )
    ON CONFLICT (idempotency_key) DO NOTHING;

    SELECT monthly_spend_cap_cents INTO v_cap_cents
    FROM tenants
    WHERE id = p_tenant_id;

    IF v_cap_cents IS NOT NULL AND v_cap_cents > 0 THEN
        SELECT COALESCE(SUM(amount_cents), 0) INTO v_cycle_spend
        FROM spend_ledger
        WHERE tenant_id = p_tenant_id
          AND created_at >= date_trunc('month', NOW())
          AND entry_type IN ('base_fee', 'token_overage', 'storage_overage');

        o_cap_percent := ROUND((v_cycle_spend::numeric / v_cap_cents::numeric) * 100, 2);
    ELSE
        o_cap_percent := 0;
    END IF;
END;
$$;
