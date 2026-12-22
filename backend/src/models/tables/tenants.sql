-- Database: platform_control_db
-- Root client company (tenant) accounts managed by Super-Admin and Tenant Owners.

CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS tenants (
    id                       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name                     TEXT NOT NULL,
    slug                     TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$'),
    tenancy_mode             TEXT NOT NULL DEFAULT 'shared_rls'
                             CHECK (tenancy_mode IN ('shared_rls', 'dedicated_db')),
    db_name                  TEXT UNIQUE
                             CHECK (db_name IS NULL OR db_name ~ '^db_t_[a-z0-9]{16,32}$'),
    schema_version           INTEGER NOT NULL DEFAULT 1,
    migration_status         TEXT NOT NULL DEFAULT 'up_to_date'
                             CHECK (migration_status IN ('up_to_date', 'pending', 'running', 'failed')),
    status                   TEXT NOT NULL DEFAULT 'trial'
                             CHECK (status IN ('trial', 'active', 'suspended', 'archived')),
    billing_email            CITEXT NOT NULL,
    legal_address            TEXT,
    tax_id                   TEXT,
    monthly_spend_cap_cents  BIGINT CHECK (monthly_spend_cap_cents IS NULL OR monthly_spend_cap_cents >= 0),
    created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tenants_status ON tenants (status);
CREATE INDEX IF NOT EXISTS idx_tenants_tenancy_mode ON tenants (tenancy_mode);
