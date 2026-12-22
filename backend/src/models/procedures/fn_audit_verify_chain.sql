-- Function: fn_audit_verify_chain
-- Database: platform_control_db & shared_data_plane_db / db_t_<ulid>
-- Category: Audit & Reliability
-- Purpose: Walk audit_logs partitions sequentially, recompute SHA-256 hashes, and return chain integrity status.

CREATE OR REPLACE FUNCTION fn_audit_verify_chain(
    p_tenant_id  UUID,
    p_from       TIMESTAMPTZ DEFAULT '-infinity',
    p_to         TIMESTAMPTZ DEFAULT 'infinity'
)
RETURNS TABLE (
    is_valid         BOOLEAN,
    checked_rows     BIGINT,
    first_broken_id  BIGINT
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_rec         RECORD;
    v_expected    BYTEA;
    v_prev        BYTEA := decode('00', 'hex');
    v_count       BIGINT := 0;
BEGIN
    FOR v_rec IN
        SELECT *
        FROM control_audit_logs
        WHERE tenant_id IS NOT DISTINCT FROM p_tenant_id
          AND created_at >= p_from
          AND created_at <= p_to
        ORDER BY created_at ASC, id ASC
    LOOP
        v_count := v_count + 1;

        IF v_rec.prev_hash <> v_prev THEN
            RETURN QUERY SELECT FALSE, v_count, v_rec.id;
            RETURN;
        END IF;

        v_expected := digest(
            v_rec.prev_hash
            || convert_to(
                COALESCE(v_rec.tenant_id::text, '') || '|' ||
                COALESCE(v_rec.actor_id::text, '') || '|' ||
                v_rec.action || '|' ||
                v_rec.resource_type || '|' ||
                COALESCE(v_rec.resource_id, '') || '|' ||
                COALESCE(v_rec.payload_jsonb::text, '{}') || '|' ||
                v_rec.created_at::text,
                'UTF8'
            ),
            'sha256'
        );

        IF v_rec.row_hash <> v_expected THEN
            RETURN QUERY SELECT FALSE, v_count, v_rec.id;
            RETURN;
        END IF;

        v_prev := v_rec.row_hash;
    END LOOP;

    RETURN QUERY SELECT TRUE, v_count, NULL::BIGINT;
END;
$$;
