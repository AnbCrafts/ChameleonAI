-- Database: platform_control_db
-- Platform commercial plans (Starter, Growth, Enterprise, custom plans) managed by Super-Admin.

CREATE TABLE IF NOT EXISTS plans (
    id                           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code                         TEXT NOT NULL UNIQUE,
    name                         TEXT NOT NULL,
    monthly_base_cents           BIGINT NOT NULL CHECK (monthly_base_cents >= 0),
    included_bots                INTEGER NOT NULL DEFAULT 1 CHECK (included_bots >= 0),
    included_tokens_monthly      BIGINT NOT NULL DEFAULT 500000 CHECK (included_tokens_monthly >= 0),
    included_storage_mb          INTEGER NOT NULL DEFAULT 500 CHECK (included_storage_mb >= 0),
    overage_per_1m_tokens_cents  INTEGER NOT NULL DEFAULT 0 CHECK (overage_per_1m_tokens_cents >= 0),
    dedicated_db_addon_cents     BIGINT NOT NULL DEFAULT 0 CHECK (dedicated_db_addon_cents >= 0),
    features_jsonb               JSONB NOT NULL DEFAULT '{}'::jsonb,
    is_public                    BOOLEAN NOT NULL DEFAULT TRUE,
    is_active                    BOOLEAN NOT NULL DEFAULT TRUE,
    created_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_plans_public_active ON plans (is_public, is_active);
