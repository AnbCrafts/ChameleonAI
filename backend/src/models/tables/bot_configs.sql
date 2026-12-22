-- Database: platform_control_db
-- Active runtime configuration per chatbot (1:1 with chatbots, synced to Redis TenantRuntimeBundle).

CREATE TABLE IF NOT EXISTS bot_configs (
    bot_id                    UUID PRIMARY KEY REFERENCES chatbots(id) ON DELETE CASCADE,
    tenant_id                 UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    active_prompt_version_id  UUID REFERENCES prompt_versions(id) ON DELETE SET NULL,
    company_profile_jsonb     JSONB NOT NULL DEFAULT '{}'::jsonb,
    theme_jsonb               JSONB NOT NULL DEFAULT '{}'::jsonb,
    formatting_logic_jsonb    JSONB NOT NULL DEFAULT '{}'::jsonb,
    guardrails_jsonb          JSONB NOT NULL DEFAULT '{}'::jsonb,
    llm_provider              TEXT NOT NULL DEFAULT 'openai',
    llm_model                 TEXT NOT NULL DEFAULT 'gpt-4o-mini',
    embedding_model           TEXT NOT NULL DEFAULT 'text-embedding-3-small',
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_bot_configs_tenant_id ON bot_configs (tenant_id);
