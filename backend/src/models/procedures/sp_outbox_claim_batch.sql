-- Procedure: sp_outbox_claim_batch
-- Database: platform_control_db
-- Category: Audit & Reliability
-- Purpose: Claim pending outbox_events rows using SELECT ... FOR UPDATE SKIP LOCKED for RabbitMQ publishing.

CREATE OR REPLACE FUNCTION fn_outbox_claim_batch(
    p_batch_size INTEGER DEFAULT 50
)
RETURNS TABLE (
    id              UUID,
    aggregate_type  TEXT,
    aggregate_id    UUID,
    event_type      TEXT,
    payload_jsonb   JSONB,
    correlation_id  TEXT,
    retry_count     INTEGER,
    created_at      TIMESTAMPTZ
)
LANGUAGE sql
AS $$
    SELECT
        o.id,
        o.aggregate_type,
        o.aggregate_id,
        o.event_type,
        o.payload_jsonb,
        o.correlation_id,
        o.retry_count,
        o.created_at
    FROM outbox_events o
    WHERE o.status = 'pending'
    ORDER BY o.created_at ASC
    LIMIT p_batch_size
    FOR UPDATE SKIP LOCKED;
$$;
