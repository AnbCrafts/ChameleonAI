-- ============================================================================
-- ChameleonAI — Sample Seed Data for Testing & Local Development
-- ============================================================================
-- Section 1: Run against `platform_control_db`
-- Section 2: Run against `shared_data_plane_db` (uses SET LOCAL app.tenant_id for RLS)
-- ============================================================================


-- ============================================================================
-- SECTION 1: platform_control_db
-- ============================================================================
BEGIN;

-- 1. Users (Super-Admin + Tenant Users)
INSERT INTO users (id, email, full_name, password_hash, is_super_admin, mfa_enabled, status)
VALUES
    ('00000000-0000-0000-0000-000000000001', 'superadmin@chameleonai.dev', 'Platform Operator', '$argon2id$v=19$m=65536,t=3,p=4$samplehashsuperadmin', TRUE, TRUE, 'active'),
    ('00000000-0000-0000-0000-000000000002', 'alice@acme.com', 'Alice Johnson', '$argon2id$v=19$m=65536,t=3,p=4$samplehashalice', FALSE, TRUE, 'active'),
    ('00000000-0000-0000-0000-000000000003', 'bob@acme.com', 'Bob Smith', '$argon2id$v=19$m=65536,t=3,p=4$samplehashbob', FALSE, FALSE, 'active'),
    ('00000000-0000-0000-0000-000000000004', 'carol@globex.io', 'Carol Danvers', '$argon2id$v=19$m=65536,t=3,p=4$samplehashcarol', FALSE, TRUE, 'active')
ON CONFLICT (id) DO NOTHING;

-- 2. Tenants
INSERT INTO tenants (id, name, slug, tenancy_mode, db_name, schema_version, migration_status, status, billing_email, monthly_spend_cap_cents)
VALUES
    ('10000000-0000-0000-0000-000000000001', 'Acme Corp', 'acme', 'shared_rls', NULL, 1, 'up_to_date', 'active', 'billing@acme.com', 50000),
    ('10000000-0000-0000-0000-000000000002', 'Globex Inc', 'globex', 'dedicated_db', 'db_t_01jfglobex0000000001', 1, 'up_to_date', 'active', 'ap@globex.io', 200000)
ON CONFLICT (id) DO NOTHING;

-- 3. Tenant Memberships & Pending Invitations
INSERT INTO tenant_memberships (id, tenant_id, user_id, role)
VALUES
    ('11000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'tenant_owner'),
    ('11000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000003', 'tenant_admin'),
    ('11000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000004', 'tenant_owner')
ON CONFLICT (tenant_id, user_id) DO NOTHING;

INSERT INTO team_invitations (id, tenant_id, email, role, token_hash, invited_by, status, expires_at)
VALUES
    ('12000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'dave@acme.com', 'tenant_editor', 'sha256_sample_invite_token_001', '00000000-0000-0000-0000-000000000002', 'pending', NOW() + INTERVAL '7 days')
ON CONFLICT (id) DO NOTHING;

-- 4. Plans
INSERT INTO plans (id, code, name, monthly_base_cents, included_bots, included_tokens_monthly, included_storage_mb, overage_per_1m_tokens_cents, dedicated_db_addon_cents, features_jsonb, is_public, is_active)
VALUES
    ('30000000-0000-0000-0000-000000000001', 'starter', 'Starter', 2900, 1, 250000, 250, 200, 0, '{"mcp_tools": false, "custom_domain": false}'::jsonb, TRUE, TRUE),
    ('30000000-0000-0000-0000-000000000002', 'growth', 'Growth', 9900, 3, 1000000, 1000, 150, 15000, '{"mcp_tools": true, "custom_domain": true}'::jsonb, TRUE, TRUE),
    ('30000000-0000-0000-0000-000000000003', 'enterprise', 'Enterprise Silo', 49900, 10, 5000000, 10000, 100, 0, '{"mcp_tools": true, "custom_domain": true, "dedicated_db": true}'::jsonb, TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

-- 5. Chatbots
INSERT INTO chatbots (id, tenant_id, name, slug, visibility_mode, public_widget_key, allowed_origins, status)
VALUES
    ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Acme Customer Support', 'acme-support', 'public_widget', 'pk_live_acme_support_001', ARRAY['https://acme.com', 'http://localhost:5173'], 'live'),
    ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'Acme Internal HR', 'acme-hr', 'internal_rls', 'pk_live_acme_hr_002', ARRAY['https://intranet.acme.com'], 'live'),
    ('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', 'Globex Sales Concierge', 'globex-sales', 'public_widget', 'pk_live_globex_sales_001', ARRAY['https://globex.io'], 'live')
ON CONFLICT (id) DO NOTHING;

-- 6. Prompt Versions & Bot Configs
INSERT INTO prompt_versions (id, bot_id, tenant_id, version_number, system_prompt, variables_jsonb, guardrails_jsonb, change_summary, status, created_by, approved_by)
VALUES
    ('21000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 1,
     'You are Acme Corp''s official support assistant. Answer strictly from retrieved company documentation and cite sources.',
     '{"company_name": "Acme Corp", "support_email": "support@acme.com"}'::jsonb,
     '{"strict_grounding": true, "pii_redaction": true, "fallback_message": "I could not find that in Acme''s documentation. Please contact support@acme.com."}'::jsonb,
     'Initial production prompt', 'published', '00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO bot_configs (bot_id, tenant_id, active_prompt_version_id, company_profile_jsonb, theme_jsonb, formatting_logic_jsonb, guardrails_jsonb, llm_provider, llm_model)
VALUES
    ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '21000000-0000-0000-0000-000000000001',
     '{"name": "Acme Corp", "industry": "SaaS", "voice": "Friendly"}'::jsonb,
     '{"primaryColor": "#2563EB", "fontFamily": "Inter", "borderRadius": "rounded", "mode": "light"}'::jsonb,
     '{"outputStyle": "rich_markdown", "showCitations": true, "maxWords": 250}'::jsonb,
     '{"strict_grounding": true, "pii_redaction": true}'::jsonb,
     'openai', 'gpt-4o-mini')
ON CONFLICT (bot_id) DO NOTHING;

-- 7. Tenant MCP Tools & API Keys
INSERT INTO tenant_mcp_tools (id, tenant_id, bot_id, name, description, endpoint_url, http_method, input_schema_jsonb, timeout_ms, access_mode, requires_human_approval, is_enabled)
VALUES
    ('22000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     'check_order_status', 'Look up customer order status by order ID.', 'https://api.acme.com/bot/orders', 'POST',
     '{"type": "object", "properties": {"order_id": {"type": "string"}}, "required": ["order_id"]}'::jsonb,
     3000, 'read_only', FALSE, TRUE),
    ('22000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     'issue_refund', 'Issue a customer refund (requires admin approval).', 'https://api.acme.com/bot/refunds', 'POST',
     '{"type": "object", "properties": {"order_id": {"type": "string"}, "amount_cents": {"type": "integer"}}, "required": ["order_id", "amount_cents"]}'::jsonb,
     3000, 'requires_user_confirmation', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO api_keys (id, tenant_id, bot_id, name, key_type, key_prefix, key_hash, scopes, created_by)
VALUES
    ('23000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     'Acme Support MCP Key', 'mcp_readonly', 'mcp_acme_7f3a', 'sha256_sample_mcp_key_hash_001', ARRAY['mcp:read'], '00000000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

-- 8. Subscriptions, Items, Plan History, Payment Methods, Invoices, Transactions & Spend Ledger
INSERT INTO subscriptions (id, tenant_id, plan_id, status, billing_cycle, current_period_start, current_period_end)
VALUES
    ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'active', 'monthly', date_trunc('month', NOW()), date_trunc('month', NOW()) + INTERVAL '1 month'),
    ('40000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003', 'active', 'monthly', date_trunc('month', NOW()), date_trunc('month', NOW()) + INTERVAL '1 month')
ON CONFLICT (id) DO NOTHING;

INSERT INTO subscription_items (id, subscription_id, tenant_id, bot_id, item_type, unit_price_cents, quantity)
VALUES
    ('41000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'bot_license', 9900, 1),
    ('41000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002', 'bot_license', 4900, 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO plan_history (id, tenant_id, subscription_id, from_plan_id, to_plan_id, reason, changed_by)
VALUES
    ('42000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'Upgraded for MCP webhook support', '00000000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO payment_methods (id, tenant_id, provider, external_pm_id, brand, last4, exp_month, exp_year, is_default)
VALUES
    ('43000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'stripe', 'pm_sample_acme_4242', 'visa', '4242', 12, 2028, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO invoices (id, tenant_id, subscription_id, invoice_number, billing_period_start, billing_period_end, subtotal_cents, tax_cents, total_cents, status, paid_at)
VALUES
    ('44000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'INV-2026-1001', date_trunc('month', NOW()) - INTERVAL '1 month', date_trunc('month', NOW()), 14800, 0, 14800, 'paid', NOW() - INTERVAL '15 days')
ON CONFLICT (id) DO NOTHING;

INSERT INTO payment_transactions (id, invoice_id, tenant_id, payment_method_id, amount_cents, currency, status, gateway_tx_id)
VALUES
    ('45000000-0000-0000-0000-000000000001', '44000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', 14800, 'USD', 'succeeded', 'ch_sample_tx_001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO spend_ledger (tenant_id, bot_id, entry_type, amount_cents, tokens_delta, idempotency_key, reference_id)
VALUES
    ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'base_fee', 9900, 0, 'seed_ledger_001', 'INV-2026-1001'),
    ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'token_overage', 420, 280000, 'seed_ledger_002', 'usage_rollup_001')
ON CONFLICT (idempotency_key) DO NOTHING;

-- 9. Tenant Requests (e.g. Plan Upgrade Request for Admin Panel) & MCP Pending Approvals
INSERT INTO tenant_requests (id, tenant_id, bot_id, requested_plan_id, request_type, status, payload_jsonb, submitted_by, correlation_id)
VALUES
    ('50000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', NULL, '30000000-0000-0000-0000-000000000003',
     'plan_change', 'under_review', '{"note": "Requesting upgrade to Enterprise Silo for HIPAA compliance"}'::jsonb, '00000000-0000-0000-0000-000000000002', 'req_seed_001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO mcp_pending_approvals (id, tenant_id, bot_id, tool_id, session_id, arguments_jsonb, triggering_message, status, idempotency_key, expires_at)
VALUES
    ('51000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     '22000000-0000-0000-0000-000000000002', '60000000-0000-0000-0000-000000000001',
     '{"order_id": "ORD-9012", "amount_cents": 4900}'::jsonb, 'Please refund my damaged order ORD-9012', 'pending', 'mcp_appr_seed_001', NOW() + INTERVAL '24 hours')
ON CONFLICT (id) DO NOTHING;

-- 10. Security Blocked Attempts & Control Audit Log
INSERT INTO security_blocked_attempts (tenant_id, bot_id, attempt_type, origin, ip_address, correlation_id)
VALUES
    ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'invalid_origin', 'https://evil-scraper.example', '203.0.113.45', 'req_sec_001');

INSERT INTO control_audit_logs (tenant_id, actor_id, actor_role, action, resource_type, resource_id, payload_jsonb, prev_hash, row_hash)
VALUES
    ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'tenant_owner', 'PROMPT_PUBLISHED', 'prompt_versions',
     '21000000-0000-0000-0000-000000000001', '{"version": 1}'::jsonb, decode('00', 'hex'), digest('genesis|PROMPT_PUBLISHED|v1', 'sha256'));

COMMIT;


-- ============================================================================
-- SECTION 2: shared_data_plane_db
-- ============================================================================
BEGIN;

-- Ensure default partitions exist for partitioned tables in local dev/testing
CREATE TABLE IF NOT EXISTS chat_messages_default PARTITION OF chat_messages DEFAULT;
CREATE TABLE IF NOT EXISTS audit_logs_default PARTITION OF audit_logs DEFAULT;

-- Bind RLS context to Acme Corp for insertion
SET LOCAL app.tenant_id = '10000000-0000-0000-0000-000000000001';
SET LOCAL app.visibility_scope = 'internal_only';

-- 1. Knowledge Files & Chunks
INSERT INTO knowledge_files (id, tenant_id, bot_id, file_name, source_type, mime_type, file_size_bytes, storage_key, sha256_checksum, visibility_scope, pipeline_status, chunk_count, uploaded_by, indexed_at)
VALUES
    ('70000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     'acme-refund-policy.pdf', 'pdf', 'application/pdf', 245760, 'tenants/acme/bots/support/acme-refund-policy.pdf',
     'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', 'public', 'indexed', 1, '00000000-0000-0000-0000-000000000002', NOW())
ON CONFLICT (id) DO NOTHING;

INSERT INTO knowledge_chunks (id, tenant_id, bot_id, file_id, chunk_index, page_number, section_heading, content, token_count, visibility_scope, metadata_jsonb, embedding)
VALUES
    ('71000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     '70000000-0000-0000-0000-000000000001', 0, 1, '30-Day Return Policy',
     'Acme Corp offers a full 30-day refund on unused items returned in original packaging. Damaged items qualify for instant replacement or refund.',
     28, 'public', '{"file_name": "acme-refund-policy.pdf", "page": 1}'::jsonb, array_fill(0.01::real, ARRAY[1536])::vector)
ON CONFLICT (id) DO NOTHING;

-- 2. Chat Sessions & Messages
INSERT INTO chat_sessions (id, tenant_id, bot_id, channel, end_user_ref, visibility_scope, message_count)
VALUES
    ('60000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'widget', 'visitor_anon_881', 'public', 2)
ON CONFLICT (id) DO NOTHING;

INSERT INTO chat_messages (id, tenant_id, bot_id, session_id, role, content, prompt_version_id, retrieved_chunk_ids, input_tokens, output_tokens, ttft_ms, model_used)
VALUES
    ('61000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     '60000000-0000-0000-0000-000000000001', 'user', 'What is your refund policy for damaged items?', NULL, '{}', 12, 0, NULL, NULL),
    ('61000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     '60000000-0000-0000-0000-000000000001', 'assistant', 'Damaged items qualify for an instant replacement or full refund under Acme Corp''s 30-day policy [1].',
     '21000000-0000-0000-0000-000000000001', ARRAY['71000000-0000-0000-0000-000000000001']::uuid[], 180, 24, 420, 'gpt-4o-mini')
ON CONFLICT DO NOTHING;

-- 3. RAG Evaluations, MCP Tool Executions, Audit Logs & Daily Metrics
INSERT INTO rag_evaluations (id, tenant_id, bot_id, session_id, message_id, user_query, top_rrf_score, is_grounded, fallback_triggered, user_rating)
VALUES
    ('62000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
     '60000000-0000-0000-0000-000000000001', '61000000-0000-0000-0000-000000000002', 'What is your refund policy for damaged items?', 0.0325, TRUE, FALSE, 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO mcp_tool_executions (tenant_id, bot_id, session_id, tool_id, tool_name, status, latency_ms, http_status, correlation_id)
VALUES
    ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '60000000-0000-0000-0000-000000000001',
     '22000000-0000-0000-0000-000000000001', 'check_order_status', 'success', 185, 200, 'req_chat_seed_001');

INSERT INTO audit_logs (tenant_id, bot_id, actor_id, actor_type, action, resource_type, resource_id, provenance_jsonb, prev_hash, row_hash)
VALUES
    ('10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', NULL, 'end_user', 'CHAT_GENERATED', 'chat_messages',
     '61000000-0000-0000-0000-000000000002', '{"prompt_version": 1, "chunk_ids": ["71000000-0000-0000-0000-000000000001"]}'::jsonb,
     decode('00', 'hex'), digest('genesis|CHAT_GENERATED|61000000-0000-0000-0000-000000000002', 'sha256'));

INSERT INTO daily_bot_metrics (metric_date, tenant_id, bot_id, channel, conversations_count, messages_count, grounded_count, fallback_count, thumbs_up_count, thumbs_down_count, avg_ttft_ms, total_input_tokens, total_output_tokens, mcp_calls_count)
VALUES
    (CURRENT_DATE, '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'widget', 1, 2, 1, 0, 1, 0, 420, 192, 24, 1)
ON CONFLICT (metric_date, tenant_id, bot_id, channel) DO NOTHING;

COMMIT;
