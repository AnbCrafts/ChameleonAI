-- Database: platform_control_db
-- Individual chatbots purchased and operated by a Tenant (1:N).

CREATE TABLE IF NOT EXISTS chatbots (
    id                         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id                  UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    name                       TEXT NOT NULL,
    slug                       TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$'),
    visibility_mode            TEXT NOT NULL DEFAULT 'public_widget'
                               CHECK (visibility_mode IN ('public_widget', 'internal_rls', 'api_only')),
    public_widget_key          TEXT NOT NULL UNIQUE,
    allowed_origins            TEXT[] NOT NULL DEFAULT '{}',
    custom_domain              TEXT UNIQUE,
    domain_verification_token  TEXT,
    ssl_status                 TEXT NOT NULL DEFAULT 'none'
                               CHECK (ssl_status IN ('none', 'pending_dns', 'issuing_tls', 'active')),
    status                     TEXT NOT NULL DEFAULT 'draft'
                               CHECK (status IN ('draft', 'provisioning', 'live', 'paused', 'archived')),
    created_at                 TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                 TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chatbots_tenant_id ON chatbots (tenant_id);
CREATE INDEX IF NOT EXISTS idx_chatbots_status ON chatbots (status);
