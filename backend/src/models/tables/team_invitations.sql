-- Database: platform_control_db
-- Pending team member invitations shown in Tenant Approvals & RBAC.

CREATE TABLE IF NOT EXISTS team_invitations (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id   UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    email       CITEXT NOT NULL,
    role        TEXT NOT NULL
                CHECK (role IN (
                    'tenant_owner',
                    'tenant_admin',
                    'tenant_billing',
                    'tenant_developer',
                    'tenant_editor',
                    'tenant_viewer'
                )),
    token_hash  TEXT NOT NULL UNIQUE,
    invited_by  UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    status      TEXT NOT NULL DEFAULT 'pending'
                CHECK (status IN ('pending', 'accepted', 'revoked', 'expired')),
    expires_at  TIMESTAMPTZ NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_team_invitations_tenant_status
    ON team_invitations (tenant_id, status);
