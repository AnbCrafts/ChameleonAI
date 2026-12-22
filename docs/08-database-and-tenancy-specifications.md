# ChameleonAI — Database & Tenancy Specifications (`DatabaseAndTenancySpecifications`)

> **Document Purpose:** Complete inventory of every PostgreSQL table, relationship (ERD), column role, index strategy, partitioning rule, and Row-Level Security (RLS) policy required across **ChameleonAI**—covering **Platform Super-Admin**, **Tenant Portal**, **End-User Chat**, **Security & Auth**, **Audit & Logs**, **Analytics & Stats**, **Billing, Plans & Payment Histories**, and **AI / RAG / MCP**.

---

## 1. Database Topology & Least-Privilege Roles

ChameleonAI separates state into **two logical planes** (and **three database templates**) hosted on **PostgreSQL 17** behind **PgBouncer (`transaction` pooling mode)**:

| Database | Tier / Role | Purpose |
| :--- | :--- | :--- |
| **`platform_control_db`** | Shared Control Plane | Platform users, RBAC, tenants, purchased chatbots, configs, prompt versions, plans, subscriptions, invoices, payments, spend ledger, pending requests, outbox events, and security logs. |
| **`shared_data_plane_db`** | Default Core Tier (`shared_rls`) | Knowledge files, vector chunks, chat sessions, messages, RAG evaluations, MCP tool logs, daily metrics, and hash-chained audit logs for standard tenants—isolated by **PostgreSQL RLS**. |
| **`tenant_template_db` → `db_t_<ulid>`** | Enterprise Silo Tier (`dedicated_db`) | Identical schema to `shared_data_plane_db`, cloned per Enterprise tenant for physical isolation, custom retention, and noisy-neighbor caps. |

### Least-Privilege Database Roles (Zero Superuser in Application Code)
* **`svc_control_rw`**: Read/write on `platform_control_db` only.
* **`svc_provisioner`**: Has `CREATEDB` (non-superuser) to clone `tenant_template_db` into `db_t_<ulid>`.
* **`svc_tenant_rw`**: Read/write on Data-Plane tables (used by RAG Ingestion Worker, Chat Logger, and Audit Writer).
* **`svc_tenant_ro`**: **`SELECT`-only** on Data-Plane tables (used exclusively by RAG Retrieval and the ChameleonAI MCP Server to block SQL mutation even under prompt injection).

---

## 2. Entity-Relationship Diagrams (ERD)

### A. Control Plane ERD (`platform_control_db`)

```mermaid
erDiagram
    users ||--o{ refresh_tokens : "has"
    users ||--o{ user_sessions : "opens"
    users ||--o{ tenant_memberships : "belongs_to"
    tenants ||--o{ tenant_memberships : "has_members"
    tenants ||--o{ team_invitations : "sends"
    tenants ||--o{ api_keys : "owns"
    tenants ||--o{ chatbots : "purchases"
    chatbots ||--|| bot_configs : "active_config"
    chatbots ||--o{ prompt_versions : "versions"
    chatbots ||--o{ tenant_mcp_tools : "registers"
    chatbots ||--o{ api_keys : "scoped_to"

    plans ||--o{ subscriptions : "defines"
    plans ||--o{ tenant_requests : "requested_via"
    tenants ||--o{ subscriptions : "subscribes"
    subscriptions ||--o{ subscription_items : "contains"
    chatbots ||--o{ subscription_items : "billed_via"
    subscriptions ||--o{ plan_history : "tracks"
    tenants ||--o{ payment_methods : "saves"
    subscriptions ||--o{ invoices : "generates"
    invoices ||--o{ payment_transactions : "settled_by"
    tenants ||--o{ spend_ledger : "accrues"

    tenants ||--o{ tenant_requests : "submits"
    tenants ||--o{ mcp_pending_approvals : "reviews"
    chatbots ||--o{ mcp_pending_approvals : "pauses_for"
    tenants ||--o{ tenant_db_migrations : "tracks_db"
    tenants ||--o{ security_blocked_attempts : "targeted_by"
    tenants ||--o{ control_audit_logs : "audited_in"
```

### B. Data Plane ERD (`shared_data_plane_db` & `db_t_<ulid>`)

```mermaid
erDiagram
    knowledge_files ||--o{ knowledge_chunks : "splits_into"
    chat_sessions ||--o{ chat_messages : "contains"
    chat_messages ||--o{ rag_evaluations : "evaluated_by"
    chat_sessions ||--o{ mcp_tool_executions : "invokes"
```

*(Note: `tenant_id` and `bot_id` are stored as indexed UUID/ULID columns in every Data-Plane table—no cross-database foreign keys exist between `platform_control_db` and the Data Plane; consistency is maintained via Outbox events and Redis `TenantRuntimeBundle`.)*

---

## 3. Complete Table List — `platform_control_db` (Control Plane)

### A. Users, Auth, RBAC & Security POV
| Table | Purpose & POV | Key Columns & Types | Relationships & Constraints |
| :--- | :--- | :--- | :--- |
| **`users`** | Global user accounts (Platform Super-Admins & Tenant staff). | `id` (UUID PK), `email` (CITEXT UNIQUE), `full_name` (TEXT), `password_hash` (TEXT, Argon2id), `is_super_admin` (BOOLEAN), `mfa_enabled` (BOOLEAN), `mfa_secret_enc` (TEXT), `status` (`active \| locked \| disabled`), `last_login_at`, `created_at` | Referenced by `tenant_memberships`, `refresh_tokens`, `user_sessions`, `prompt_versions`. |
| **`refresh_tokens`** | Stateful refresh token rotation & theft reuse detection. | `id` (UUID PK), `user_id` (UUID FK), `family_id` (UUID), `token_hash` (TEXT UNIQUE), `replaced_by_id` (UUID FK self), `ip_address` (INET), `user_agent` (TEXT), `expires_at`, `revoked_at`, `created_at` | `user_id -> users(id) ON DELETE CASCADE`. Reuse of a revoked/replaced token revokes the entire `family_id`. |
| **`user_sessions`** | Active login sessions shown in Admin/Tenant Security tab. | `id` (UUID PK), `user_id` (UUID FK), `tenant_id` (UUID FK NULL), `ip_address` (INET), `device_label` (TEXT), `last_seen_at`, `expires_at`, `revoked_at` | `user_id -> users(id)`, `tenant_id -> tenants(id)`. |
| **`tenant_memberships`** | Maps users to companies with strict RBAC roles. | `id` (UUID PK), `tenant_id` (UUID FK), `user_id` (UUID FK), `role` (`tenant_owner \| tenant_admin \| tenant_billing \| tenant_developer \| tenant_editor \| tenant_viewer`), `created_at` | `UNIQUE(tenant_id, user_id)`. `tenant_id -> tenants(id)`, `user_id -> users(id)`. |
| **`team_invitations`** | Pending staff invites visible in Tenant Approvals & RBAC. | `id` (UUID PK), `tenant_id` (UUID FK), `email` (CITEXT), `role` (TEXT), `token_hash` (TEXT UNIQUE), `invited_by` (UUID FK), `status` (`pending \| accepted \| revoked \| expired`), `expires_at`, `created_at` | `tenant_id -> tenants(id)`, `invited_by -> users(id)`. |
| **`api_keys`** | Scoped API & MCP keys (`sk_live_*`, `mcp_*`)—never stores plaintext. | `id` (UUID PK), `tenant_id` (UUID FK), `bot_id` (UUID FK NULL), `name` (TEXT), `key_type` (`backend_rw \| chat_public \| mcp_readonly`), `key_prefix` (TEXT), `key_hash` (TEXT UNIQUE), `scopes` (TEXT[]), `last_used_at`, `expires_at`, `revoked_at`, `created_by` (UUID FK) | `tenant_id -> tenants(id)`, `bot_id -> chatbots(id)`. `bot_id IS NULL` = org-wide key. |
| **`security_blocked_attempts`** | Logs blocked widget spoofing, bad Origins, and rate-limit hits. | `id` (BIGSERIAL PK), `tenant_id` (UUID FK NULL), `bot_id` (UUID FK NULL), `attempt_type` (`invalid_origin \| invalid_widget_key \| rate_limit \| invalid_jwt`), `origin` (TEXT), `ip_address` (INET), `user_agent` (TEXT), `correlation_id` (TEXT), `created_at` | Powers Super-Admin Security Monitor & Tenant Origin Spoofing Log. |

---

### B. Tenants, Chatbots & Configuration POV
| Table | Purpose & POV | Key Columns & Types | Relationships & Constraints |
| :--- | :--- | :--- | :--- |
| **`tenants`** | Client company accounts managed by Super-Admin & Tenant Owners. | `id` (UUID PK), `name` (TEXT), `slug` (TEXT UNIQUE), `tenancy_mode` (`shared_rls \| dedicated_db`), `db_name` (TEXT UNIQUE NULL), `schema_version` (INT), `migration_status` (`up_to_date \| pending \| failed`), `status` (`trial \| active \| suspended \| archived`), `billing_email` (CITEXT), `legal_address` (TEXT), `tax_id` (TEXT), `monthly_spend_cap_cents` (BIGINT), `created_at` | Root entity for all tenant-owned resources. |
| **`chatbots`** | Individual chatbots purchased/operated by a Tenant (1:N). | `id` (UUID PK), `tenant_id` (UUID FK), `name` (TEXT), `slug` (TEXT UNIQUE), `visibility_mode` (`public_widget \| internal_rls \| api_only`), `public_widget_key` (TEXT UNIQUE), `allowed_origins` (TEXT[]), `custom_domain` (TEXT UNIQUE NULL), `domain_verification_token` (TEXT), `ssl_status` (`none \| pending_dns \| issuing_tls \| active`), `status` (`draft \| provisioning \| live \| paused \| archived`), `created_at` | `tenant_id -> tenants(id)`. `slug` routes `<slug>.chat.chameleonai.dev` & `<slug>.api.chameleonai.dev`. |
| **`bot_configs`** | Active runtime configuration (synced to Redis `TenantRuntimeBundle`). | `bot_id` (UUID PK/FK), `tenant_id` (UUID FK), `active_prompt_version_id` (UUID FK NULL), `company_profile_jsonb` (JSONB), `theme_jsonb` (JSONB), `formatting_logic_jsonb` (JSONB), `guardrails_jsonb` (JSONB), `llm_provider` (TEXT), `llm_model` (TEXT), `embedding_model` (TEXT), `updated_at` | 1:1 with `chatbots(id)`. Validated by shared Zod schemas before write. |
| **`prompt_versions`** | Immutable history of system prompts & guardrails for rollback/approval. | `id` (UUID PK), `bot_id` (UUID FK), `tenant_id` (UUID FK), `version_number` (INT), `system_prompt` (TEXT), `variables_jsonb` (JSONB), `guardrails_jsonb` (JSONB), `change_summary` (TEXT), `status` (`draft \| pending_approval \| published \| archived`), `created_by` (UUID FK), `approved_by` (UUID FK NULL), `created_at` | `UNIQUE(bot_id, version_number)`. `bot_id -> chatbots(id)`. |
| **`tenant_mcp_tools`** | External company backend webhooks exposed as MCP tools. | `id` (UUID PK), `tenant_id` (UUID FK), `bot_id` (UUID FK), `name` (TEXT), `description` (TEXT), `endpoint_url` (TEXT), `http_method` (`GET \| POST \| PUT`), `input_schema_jsonb` (JSONB), `headers_enc` (TEXT), `hmac_secret_enc` (TEXT), `timeout_ms` (INT DEFAULT 3000), `access_mode` (`read_only \| requires_user_confirmation`), `requires_human_approval` (BOOLEAN), `is_enabled` (BOOLEAN), `created_at` | `UNIQUE(bot_id, name)`. Secrets encrypted at rest via `pgcrypto` / envelope key. |

---

### C. Plans, Subscriptions, Payments, Invoices & Histories POV
| Table | Purpose & POV | Key Columns & Types | Relationships & Constraints |
| :--- | :--- | :--- | :--- |
| **`plans`** | Platform commercial tiers (`Starter`, `Growth`, `Enterprise`, custom plans) managed in Super-Admin Panel. | `id` (UUID PK), `code` (TEXT UNIQUE), `name` (TEXT), `monthly_base_cents` (BIGINT), `included_bots` (INT), `included_tokens_monthly` (BIGINT), `included_storage_mb` (INT), `overage_per_1m_tokens_cents` (INT), `dedicated_db_addon_cents` (BIGINT), `features_jsonb` (JSONB), `is_public` (BOOLEAN), `is_active` (BOOLEAN) | Referenced by `subscriptions`, `plan_history`, and `tenant_requests`. |
| **`subscriptions`** | Active commercial subscription per tenant. | `id` (UUID PK), `tenant_id` (UUID FK), `plan_id` (UUID FK), `status` (`trialing \| active \| past_due \| canceled`), `billing_cycle` (`monthly \| annual`), `current_period_start`, `current_period_end`, `cancel_at_period_end` (BOOLEAN), `external_customer_id` (TEXT), `external_sub_id` (TEXT), `created_at` | `tenant_id -> tenants(id)`, `plan_id -> plans(id)`. |
| **`subscription_items`** | Itemized purchased bots & add-ons (Dedicated DB, extra storage). | `id` (UUID PK), `subscription_id` (UUID FK), `tenant_id` (UUID FK), `bot_id` (UUID FK NULL), `item_type` (`bot_license \| dedicated_db_addon \| extra_storage`), `unit_price_cents` (BIGINT), `quantity` (INT), `auto_renew` (BOOLEAN), `created_at` | `subscription_id -> subscriptions(id)`, `bot_id -> chatbots(id)`. |
| **`plan_history`** | Immutable log of plan upgrades, downgrades, and tier changes. | `id` (UUID PK), `tenant_id` (UUID FK), `subscription_id` (UUID FK), `from_plan_id` (UUID FK NULL), `to_plan_id` (UUID FK), `reason` (TEXT), `changed_by` (UUID FK), `effective_at`, `created_at` | Audit trail for Super-Admin MRR waterfall & Tenant billing history. |
| **`payment_methods`** | Tokenized cards/payment methods (no raw card numbers). | `id` (UUID PK), `tenant_id` (UUID FK), `provider` (`stripe \| razorpay`), `external_pm_id` (TEXT), `brand` (TEXT), `last4` (CHAR(4)), `exp_month` (SMALLINT), `exp_year` (SMALLINT), `is_default` (BOOLEAN), `created_at` | `tenant_id -> tenants(id)`. |
| **`invoices`** | Monthly/cycle billing statements & PDF links. | `id` (UUID PK), `tenant_id` (UUID FK), `subscription_id` (UUID FK), `invoice_number` (TEXT UNIQUE), `billing_period_start`, `billing_period_end`, `subtotal_cents` (BIGINT), `tax_cents` (BIGINT), `credits_applied_cents` (BIGINT), `total_cents` (BIGINT), `status` (`draft \| open \| paid \| past_due \| failed \| refunded`), `pdf_storage_key` (TEXT), `due_at`, `paid_at`, `created_at` | `tenant_id -> tenants(id)`, `subscription_id -> subscriptions(id)`. |
| **`payment_transactions`** | Individual payment attempts, retries, and refunds per invoice. | `id` (UUID PK), `invoice_id` (UUID FK), `tenant_id` (UUID FK), `payment_method_id` (UUID FK NULL), `amount_cents` (BIGINT), `currency` (CHAR(3)), `status` (`pending \| succeeded \| failed \| refunded`), `gateway_tx_id` (TEXT UNIQUE), `failure_reason` (TEXT), `created_at` | `invoice_id -> invoices(id)`, `payment_method_id -> payment_methods(id)`. |
| **`spend_ledger`** | Append-only financial & metered usage ledger (per-bot cost attribution). | `id` (BIGSERIAL PK), `tenant_id` (UUID FK), `bot_id` (UUID FK NULL), `entry_type` (`base_fee \| token_overage \| storage_overage \| credit_grant \| invoice_settlement`), `amount_cents` (BIGINT), `tokens_delta` (BIGINT), `storage_bytes_delta` (BIGINT), `idempotency_key` (TEXT UNIQUE), `reference_id` (TEXT), `created_at` | Powers Tenant "Total Money Spent", "Cost by Chatbot", and Super-Admin margin tracking. |

---

### D. Pending Requests, Approvals, Provisioning & Reliability POV
| Table | Purpose & POV | Key Columns & Types | Relationships & Constraints |
| :--- | :--- | :--- | :--- |
| **`tenant_requests`** | Outgoing tenant requests reviewed in Super-Admin Panel (plan requests, DB upgrades, quotas, DNS/SSL, GDPR exports, support). | `id` (UUID PK), `tenant_id` (UUID FK), `bot_id` (UUID FK NULL), `requested_plan_id` (UUID FK NULL), `request_type` (`plan_subscription \| plan_change \| dedicated_db_upgrade \| quota_increase \| custom_domain_ssl \| data_export \| support_ticket`), `status` (`queued \| under_review \| approved \| provisioning \| completed \| rejected`), `payload_jsonb` (JSONB), `submitted_by` (UUID FK), `reviewer_id` (UUID FK NULL), `reviewer_notes` (TEXT), `correlation_id` (TEXT), `created_at`, `resolved_at` | `requested_plan_id -> plans(id)`. When a Super-Admin approves a plan request, it updates `subscriptions`, inserts into `plan_history`, and triggers `outbox_events`. |
| **`mcp_pending_approvals`** | Human-in-the-loop pause queue for high-risk MCP tool calls. | `id` (UUID PK), `tenant_id` (UUID FK), `bot_id` (UUID FK), `tool_id` (UUID FK), `session_id` (UUID), `arguments_jsonb` (JSONB), `triggering_message` (TEXT), `status` (`pending \| approved \| rejected \| expired \| executed`), `idempotency_key` (TEXT UNIQUE), `decided_by` (UUID FK NULL), `decision_reason` (TEXT), `expires_at`, `created_at` | `tool_id -> tenant_mcp_tools(id)`. Prevents double-execution on double-click. |
| **`tenant_db_migrations`** | Tracks rolling schema migrations across dedicated `db_t_<ulid>` databases. | `id` (BIGSERIAL PK), `tenant_id` (UUID FK), `db_name` (TEXT), `target_version` (INT), `status` (`pending \| running \| succeeded \| failed`), `error_message` (TEXT), `started_at`, `finished_at` | Powers Super-Admin Rolling Schema Migration Console. |
| **`outbox_events`** | Transactional Outbox ensuring zero dual-write loss to RabbitMQ. | `id` (UUID PK), `aggregate_type` (TEXT), `aggregate_id` (UUID), `event_type` (TEXT), `payload_jsonb` (JSONB), `correlation_id` (TEXT), `status` (`pending \| published \| failed`), `retry_count` (INT), `created_at`, `published_at` | Polled via `FOR UPDATE SKIP LOCKED` + `LISTEN/NOTIFY` by Outbox Relay Service. |
| **`processed_events`** | Consumer idempotency guard (`ON CONFLICT DO NOTHING`). | `event_id` (UUID), `consumer_name` (TEXT), `processed_at` (TIMESTAMPTZ) | `PRIMARY KEY(event_id, consumer_name)`. |
| **`control_audit_logs`** | Hash-chained Control-Plane audit trail (config, billing, RBAC, approvals). | `id` (BIGSERIAL PK), `tenant_id` (UUID NULL), `actor_id` (UUID NULL), `actor_role` (TEXT), `action` (TEXT), `resource_type` (TEXT), `resource_id` (TEXT), `payload_jsonb` (JSONB), `ip_address` (INET), `prev_hash` (BYTEA), `row_hash` (BYTEA), `created_at` | `BEFORE UPDATE OR DELETE` trigger blocks tampering; `row_hash = digest(prev_hash \|\| ..., 'sha256')`. |

### E. Control-Plane Materialized Views (Fast Sales & Spend Dashboards)
* **`mv_monthly_revenue`**: Aggregates `invoices`, `subscriptions`, and `spend_ledger` by month/plan for Super-Admin MRR, ARR, churn, and gross margin charts (refreshed via `REFRESH MATERIALIZED VIEW CONCURRENTLY`).
* **`mv_tenant_spend_summary`**: Pre-aggregates lifetime spend, YTD spend, and per-bot spend for the Tenant Billing Dashboard.

---

## 4. Complete Table List — `shared_data_plane_db` & `tenant_template_db` (Data Plane)

Every table below includes `tenant_id` and `bot_id`, and in `shared_data_plane_db` is protected by **Row-Level Security (RLS)** using `current_setting('app.tenant_id', true)::uuid`.

### A. Knowledge Base & Hybrid RAG POV
| Table | Purpose & POV | Key Columns & Types | Indexes & Isolation |
| :--- | :--- | :--- | :--- |
| **`knowledge_files`** | Metadata, SHA-256 deduplication, visibility, and indexing pipeline status. | `id` (UUID PK), `tenant_id` (UUID), `bot_id` (UUID), `file_name` (TEXT), `source_type` (`pdf \| docx \| md \| txt \| url \| faq`), `mime_type` (TEXT), `file_size_bytes` (BIGINT), `storage_key` (TEXT), `sha256_checksum` (CHAR(64)), `visibility_scope` (`public \| internal_only`), `pipeline_status` (`uploading \| queued \| parsing \| chunking \| embedding \| indexed \| failed`), `error_reason` (TEXT), `chunk_count` (INT), `uploaded_by` (UUID), `created_at`, `indexed_at`, `deleted_at` | RLS on `tenant_id`. Partial unique index on `(tenant_id, bot_id, sha256_checksum) WHERE deleted_at IS NULL`. |
| **`knowledge_chunks`** | Extracted text chunks, JSONB metadata, `pgvector` embeddings, and `tsvector`. | `id` (UUID PK), `tenant_id` (UUID), `bot_id` (UUID), `file_id` (UUID FK), `chunk_index` (INT), `page_number` (INT), `section_heading` (TEXT), `content` (TEXT), `token_count` (INT), `visibility_scope` (`public \| internal_only`), `metadata_jsonb` (JSONB), `embedding` (`vector(1536)`), `fts` (`tsvector GENERATED ALWAYS`), `created_at` | `file_id -> knowledge_files(id) ON DELETE CASCADE`. **HNSW** index on `embedding`, **GIN** on `fts`, **GIN (`gin_trgm_ops`)** on `content`. RLS on `tenant_id` + `visibility_scope`. |

---

### B. End-User Chat, Citations, Quality & MCP Execution POV
| Table | Purpose & POV | Key Columns & Types | Indexes & Isolation |
| :--- | :--- | :--- | :--- |
| **`chat_sessions`** | End-user conversation threads across Widget, Hosted URL, API, or MCP. | `id` (UUID PK), `tenant_id` (UUID), `bot_id` (UUID), `channel` (`widget \| hosted_url \| api \| mcp`), `end_user_ref` (TEXT NULL), `visibility_scope` (`public \| internal_only`), `rolling_summary` (TEXT), `message_count` (INT), `created_at`, `last_active_at` | Covering index `(tenant_id, bot_id, last_active_at DESC) INCLUDE (channel, message_count)`. RLS on `tenant_id`. |
| **`chat_messages`** *(Partitioned)* | Individual turns with provenance (`prompt_version_id`, `retrieved_chunk_ids`) & token/TTFT stats. | `id` (UUID), `tenant_id` (UUID), `bot_id` (UUID), `session_id` (UUID), `role` (`user \| assistant \| tool`), `content` (TEXT), `structured_payload_jsonb` (JSONB), `prompt_version_id` (UUID NULL), `retrieved_chunk_ids` (UUID[]), `input_tokens` (INT), `output_tokens` (INT), `ttft_ms` (INT), `model_used` (TEXT), `created_at` (TIMESTAMPTZ) | **Monthly `RANGE` partitioned on `created_at`**. Composite PK `(id, created_at)`. **BRIN** index on `created_at` + B-Tree on `(tenant_id, session_id, created_at)`. |
| **`rag_evaluations`** | Tracks grounding confidence, fallbacks, CSAT (`👍/👎`), and **Knowledge Gaps**. | `id` (UUID PK), `tenant_id` (UUID), `bot_id` (UUID), `session_id` (UUID), `message_id` (UUID), `user_query` (TEXT), `top_rrf_score` (REAL), `is_grounded` (BOOLEAN), `fallback_triggered` (BOOLEAN), `user_rating` (SMALLINT NULL), `feedback_comment` (TEXT), `created_at` | Partial index `WHERE fallback_triggered = true OR user_rating = -1` to power the **Knowledge Gap Report** instantaneously. |
| **`mcp_tool_executions`** | Logs every tenant webhook / MCP tool invocation, latency, and status. | `id` (BIGSERIAL PK), `tenant_id` (UUID), `bot_id` (UUID), `session_id` (UUID NULL), `tool_id` (UUID), `tool_name` (TEXT), `status` (`success \| error \| timeout \| pending_approval`), `latency_ms` (INT), `http_status` (INT NULL), `correlation_id` (TEXT), `created_at` | Indexed by `(tenant_id, bot_id, created_at DESC)` for Studio MCP Tool Execution Stats. |

---

### C. Data-Plane Audit Logs, Stats Rollups & Idempotency POV
| Table | Purpose & POV | Key Columns & Types | Indexes & Isolation |
| :--- | :--- | :--- | :--- |
| **`audit_logs`** *(Partitioned)* | Tamper-evident hash-chained log of chat provenance, file indexing, and tool runs. | `id` (BIGSERIAL), `tenant_id` (UUID), `bot_id` (UUID NULL), `actor_id` (UUID NULL), `actor_type` (`admin \| end_user \| system \| mcp_client`), `action` (TEXT), `resource_type` (TEXT), `resource_id` (TEXT), `provenance_jsonb` (JSONB), `prev_hash` (BYTEA), `row_hash` (BYTEA), `created_at` (TIMESTAMPTZ) | **Monthly `RANGE` partitioned on `created_at`**. Protected by `BEFORE UPDATE OR DELETE` immutability trigger. Keyset-paginated by `(tenant_id, created_at DESC, id DESC)`. |
| **`daily_bot_metrics`** | Pre-aggregated hourly/daily stats so dashboards never run live `COUNT(*)` scans. | `metric_date` (DATE), `tenant_id` (UUID), `bot_id` (UUID), `channel` (TEXT), `conversations_count` (INT), `messages_count` (INT), `grounded_count` (INT), `fallback_count` (INT), `thumbs_up_count` (INT), `thumbs_down_count` (INT), `avg_ttft_ms` (INT), `total_input_tokens` (BIGINT), `total_output_tokens` (BIGINT), `mcp_calls_count` (INT) | `PRIMARY KEY (metric_date, tenant_id, bot_id, channel)`. Updated incrementally or via scheduled rollup worker. |
| **`processed_events`** | Idempotency guard for `ai-ingestion-worker` RabbitMQ consumers. | `event_id` (UUID), `consumer_name` (TEXT), `processed_at` (TIMESTAMPTZ) | `PRIMARY KEY (event_id, consumer_name)`. |

---

## 5. Stored Procedures & Database Functions (Categorized by POV)

To keep multi-step state transitions atomic, prevent race conditions, and enforce security inside PostgreSQL, ChameleonAI uses **PL/pgSQL stored procedures (`CALL sp_*`) and functions (`SELECT fn_*`)** across both planes.

### A. Platform Super-Admin Procedures (`platform_control_db`)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`sp_admin_onboard_tenant`** | Onboards a new company from the Super-Admin Console. | Inserts `tenants`, creates initial `tenant_owner` in `tenant_memberships`, attaches starter/trial `subscriptions`, and inserts `TenantProvisionRequested` into `outbox_events` in one ACID transaction. |
| **`sp_admin_review_tenant_request`** | Approves or rejects a `tenant_requests` item (plan requests, dedicated DB upgrades, quota increases). | Updates `tenant_requests.status` + `reviewer_id`; if `plan_subscription` / `plan_change` is approved, updates `subscriptions`, appends `plan_history`, and emits `outbox_events`. |
| **`sp_admin_suspend_or_restore_tenant`** | Quarantines or reactivates a tenant organization. | Updates `tenants.status`, appends `control_audit_logs`, and emits Redis `TenantRuntimeBundle` invalidation via `outbox_events`. |
| **`sp_admin_refresh_sales_views`** | Refreshes Super-Admin & Tenant billing analytics views. | Executes `REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_revenue` and `mv_tenant_spend_summary`. |
| **`fn_admin_create_monthly_partitions`** | Pre-provisions monthly `RANGE` partitions ahead of time. | Creates next `N` monthly partitions for `chat_messages` and `audit_logs` in `shared_data_plane_db` and `tenant_template_db`. |

---

### B. Tenant Portal & Bot Studio Procedures (`platform_control_db`)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`sp_tenant_create_chatbot`** | Purchases and initializes a new chatbot for a tenant. | Inserts `chatbots`, default `bot_configs`, initial `prompt_versions` (`v1`), `subscription_items`, and `BotProvisionRequested` in `outbox_events`. |
| **`sp_tenant_publish_prompt_version`** | Saves and publishes a new concrete system prompt version. | Computes next `version_number`, inserts immutable `prompt_versions` row, updates `bot_configs.active_prompt_version_id`, logs `control_audit_logs`, and emits cache invalidation. |
| **`sp_tenant_rollback_prompt`** | Rolls back a bot's active prompt to a previous version. | Verifies target `prompt_versions.bot_id` ownership, updates `bot_configs.active_prompt_version_id`, logs `PROMPT_ROLLED_BACK` in `control_audit_logs`, and invalidates Redis. |
| **`sp_tenant_decide_mcp_approval`** | Approves or rejects a paused human-in-the-loop MCP tool call. | Uses `idempotency_key` guard on `mcp_pending_approvals`, updates `status` + `decided_by`, logs `control_audit_logs`, and emits execution/rejection event. |
| **`sp_tenant_accept_team_invite`** | Accepts a pending staff invitation into a tenant org. | Validates `team_invitations` token hash & `expires_at`, inserts `tenant_memberships`, marks invite `accepted`, and logs `MEMBER_JOINED`. |

---

### C. Auth & Security Procedures (`platform_control_db`)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`sp_auth_rotate_refresh_token`** | Rotates refresh tokens and detects token theft/reuse. | Looks up `refresh_tokens` by `token_hash`; if `revoked_at IS NOT NULL` or `replaced_by_id IS NOT NULL`, revokes the entire `family_id` immediately; otherwise marks old token replaced and inserts new token. |
| **`sp_auth_revoke_api_key`** | Instantly revokes an org or bot API/MCP key. | Sets `api_keys.revoked_at = now()`, logs `API_KEY_REVOKED` in `control_audit_logs`, and emits gateway cache invalidation. |
| **`sp_security_log_blocked_attempt`** | Records blocked widget spoofing and rate-limit violations. | Inserts into `security_blocked_attempts` (`invalid_origin`, `invalid_widget_key`, `rate_limit`, `invalid_jwt`) for Security Monitor dashboards. |

---

### D. Billing, Plans & Payment Procedures (`platform_control_db`)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`sp_billing_record_usage`** | Meters token/storage overages idempotently per bot. | Inserts into `spend_ledger` (`ON CONFLICT (idempotency_key) DO NOTHING`) and checks if current cycle spend crosses `80%` / `100%` of `tenants.monthly_spend_cap_cents`. |
| **`sp_billing_generate_invoice`** | Generates end-of-cycle invoices combining base + usage. | Sums active `subscription_items` + unbilled `spend_ledger` debits, applies prepaid credits, inserts `invoices` row, and emits `InvoiceGenerated` outbox event. |
| **`sp_billing_record_payment_tx`** | Reconciles payment gateway webhooks (Stripe/Razorpay). | Inserts `payment_transactions` (`ON CONFLICT (gateway_tx_id) DO NOTHING`), updates `invoices.status` (`paid \| past_due \| failed`), and appends settlement entry to `spend_ledger`. |

---

### E. AI, RAG & MCP Data-Plane Procedures (`shared_data_plane_db` & `db_t_<ulid>`)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`fn_rag_hybrid_search_rrf`** | Executes Single-SQL Hybrid RAG search for `svc_tenant_ro`. | Combines `pgvector` HNSW cosine rank + `GIN tsvector` rank + `pg_trgm` fuzzy match via **Reciprocal Rank Fusion (RRF)** (`1/(60+r_vec) + 1/(60+r_fts)`), respecting RLS `app.tenant_id` and `app.visibility_scope`. |
| **`sp_rag_commit_indexed_file`** | Atomically persists parsed & embedded document chunks. | Runs inside `SET LOCAL app.tenant_id`: records `processed_events`, deletes stale `knowledge_chunks` on re-index, bulk-inserts new chunks, and sets `knowledge_files.pipeline_status = 'indexed'`. |
| **`sp_chat_append_turn`** | Persists chat turn, provenance, evaluation & daily metrics. | Inserts user + assistant `chat_messages` (with `prompt_version_id`, `retrieved_chunk_ids`, tokens, `ttft_ms`), updates `chat_sessions`, inserts `rag_evaluations`, and upserts `daily_bot_metrics`. |

---

### F. Audit & Reliability Procedures (Control Plane & Data Plane)
| Procedure / Function | Purpose | Key Logic & Atomicity |
| :--- | :--- | :--- |
| **`sp_audit_append_hash_chained`** | Appends a tamper-evident row to `audit_logs` / `control_audit_logs`. | Acquires transaction-scoped advisory lock (`pg_advisory_xact_lock`) per tenant chain, reads latest `row_hash` as `prev_hash`, computes `pgcrypto` SHA-256 `row_hash`, and inserts row. |
| **`fn_audit_verify_chain`** | Cryptographically verifies audit log integrity for a tenant. | Walks `audit_logs` partitions sequentially (`p_tenant_id`, `p_from`, `p_to`), recomputes `digest(prev_hash \|\| ..., 'sha256')`, and returns `(is_valid, checked_rows, first_broken_id)`. |
| **`fn_audit_block_mutation`** | Trigger function enforcing append-only audit immutability. | Attached `BEFORE UPDATE OR DELETE` on `audit_logs` and `control_audit_logs`; raises `ERRCODE = '42501'` (`Audit logs are immutable`). |
| **`sp_outbox_claim_batch`** | Claims pending Outbox events for RabbitMQ publishing. | Executes `SELECT ... FROM outbox_events WHERE status = 'pending' ORDER BY created_at LIMIT p_batch_size FOR UPDATE SKIP LOCKED`. |

---

## 6. Summary of Cross-Cutting Database Guarantees

1. **Zero Cross-Tenant Leaks:** Every Data-Plane transaction begins with `SET LOCAL app.tenant_id = '<uuid>'; SET LOCAL app.visibility_scope = '<public|internal_only>';`, enforced by PostgreSQL RLS policies and `FORCE ROW LEVEL SECURITY`.
2. **No Slow `OFFSET` Pagination:** `audit_logs`, `chat_messages`, `invoices`, and `spend_ledger` use cursor/keyset pagination (`WHERE (created_at, id) < ($1, $2)`).
3. **Partition Pruning & Instant Retention:** `chat_messages` and `audit_logs` use monthly declarative `RANGE` partitioning so old partitions can be archived or dropped (`DROP TABLE`) without vacuum bloat.
4. **Cryptographic Integrity:** `control_audit_logs` and `audit_logs` chain every row's SHA-256 `row_hash` to `prev_hash` via `pgcrypto`, enabling one-click verification from both the Super-Admin and Tenant Security consoles.
