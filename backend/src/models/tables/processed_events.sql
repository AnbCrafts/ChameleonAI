-- Database: platform_control_db & shared_data_plane_db / db_t_<ulid>
-- Consumer idempotency guard (INSERT ... ON CONFLICT DO NOTHING).

CREATE TABLE IF NOT EXISTS processed_events (
    event_id       UUID NOT NULL,
    consumer_name  TEXT NOT NULL,
    processed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (event_id, consumer_name)
);
