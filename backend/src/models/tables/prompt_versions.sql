-- Database: platform_control_db
-- Immutable version history of system prompts & guardrails per chatbot.

CREATE TABLE IF NOT EXISTS prompt_versions (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    bot_id           UUID NOT NULL REFERENCES chatbots(id) ON DELETE CASCADE,
    tenant_id        UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    version_number   INTEGER NOT NULL CHECK (version_number > 0),
    system_prompt    TEXT NOT NULL,
    variables_jsonb  JSONB NOT NULL DEFAULT '{}'::jsonb,
    guardrails_jsonb JSONB NOT NULL DEFAULT '{}'::jsonb,
    change_summary   TEXT,
    status           TEXT NOT NULL DEFAULT 'published'
                     CHECK (status IN ('draft', 'pending_approval', 'published', 'archived')),
    created_by       UUID REFERENCES users(id) ON DELETE SET NULL,
    approved_by      UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (bot_id, version_number)
);

CREATE INDEX IF NOT EXISTS idx_prompt_versions_bot_created
    ON prompt_versions (bot_id, created_at DESC);
