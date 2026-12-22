-- Function: fn_admin_create_monthly_partitions
-- Database: shared_data_plane_db & tenant_template_db
-- Category: Platform Super-Admin
-- Purpose: Pre-create monthly RANGE partitions for chat_messages and audit_logs.

CREATE OR REPLACE FUNCTION fn_admin_create_monthly_partitions(
    p_months_ahead INTEGER DEFAULT 3
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_i            INTEGER;
    v_start_date   DATE;
    v_end_date     DATE;
    v_suffix       TEXT;
    v_created      INTEGER := 0;
BEGIN
    FOR v_i IN 0..p_months_ahead LOOP
        v_start_date := date_trunc('month', CURRENT_DATE)::date + (v_i || ' months')::interval;
        v_end_date   := v_start_date + INTERVAL '1 month';
        v_suffix     := to_char(v_start_date, 'YYYY_MM');

        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS chat_messages_%s PARTITION OF chat_messages FOR VALUES FROM (%L) TO (%L)',
            v_suffix, v_start_date, v_end_date
        );
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS audit_logs_%s PARTITION OF audit_logs FOR VALUES FROM (%L) TO (%L)',
            v_suffix, v_start_date, v_end_date
        );

        v_created := v_created + 2;
    END LOOP;

    RETURN v_created;
END;
$$;
