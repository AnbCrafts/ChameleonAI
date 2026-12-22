-- Database: shared_data_plane_db & tenant_template_db (db_t_<ulid>)
-- Pre-aggregated daily metrics powering Tenant & Admin analytics without live COUNT(*) scans.

CREATE TABLE IF NOT EXISTS daily_bot_metrics (
    metric_date          DATE NOT NULL,
    tenant_id            UUID NOT NULL,
    bot_id               UUID NOT NULL,
    channel              TEXT NOT NULL CHECK (channel IN ('widget', 'hosted_url', 'api', 'mcp')),
    conversations_count  INTEGER NOT NULL DEFAULT 0,
    messages_count       INTEGER NOT NULL DEFAULT 0,
    grounded_count       INTEGER NOT NULL DEFAULT 0,
    fallback_count       INTEGER NOT NULL DEFAULT 0,
    thumbs_up_count      INTEGER NOT NULL DEFAULT 0,
    thumbs_down_count    INTEGER NOT NULL DEFAULT 0,
    avg_ttft_ms          INTEGER NOT NULL DEFAULT 0,
    total_input_tokens   BIGINT NOT NULL DEFAULT 0,
    total_output_tokens  BIGINT NOT NULL DEFAULT 0,
    mcp_calls_count      INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (metric_date, tenant_id, bot_id, channel)
);

ALTER TABLE daily_bot_metrics ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_bot_metrics FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation_daily_bot_metrics ON daily_bot_metrics;
CREATE POLICY tenant_isolation_daily_bot_metrics ON daily_bot_metrics
    USING (tenant_id = current_setting('app.tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.tenant_id', true)::uuid);
