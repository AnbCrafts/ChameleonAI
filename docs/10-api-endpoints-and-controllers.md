# ChameleonAI — API Endpoints & Controllers Specification (`APISpecifications`)

> **Document Purpose:** Canonical planning specification for every **REST/SSE API endpoint, URL route, HTTP method, controller/handler name, RBAC scope, and database/procedure backing** across ChameleonAI—organized by architectural layer (**System**, **Auth**, **Platform Super-Admin**, **Tenant Portal**, **Bot Admin Studio**, **End-User UI/Widget**, and **Internal AI/MCP Cluster**).

---

## 1. Base URLs, Versioning & Edge Contracts

| Surface | Local Dev Base URL | Production Base URL |
| :--- | :--- | :--- |
| **Platform & Admin API Gateway** | `http://localhost:4000/v1` | `https://api.chameleonai.dev/v1` |
| **Tenant-Scoped Bot API** | `http://<slug>.localhost:4000/v1` | `https://<slug>.api.chameleonai.dev/v1` |
| **Python AI Orchestrator (Internal)** | `http://localhost:8001/internal/v1` | `http://ai-orchestrator:8001/internal/v1` |
| **ChameleonAI MCP Server** | `http://localhost:8002/mcp` | `https://<slug>.mcp.chameleonai.dev/mcp` |

### Standard Headers & Conventions
* **Auth:** `Authorization: Bearer <RS256_JWT>` (Admin/Tenant portals), `x-bot-key: pk_live_...` + `Origin` (Widget/Hosted UI), `x-api-key: sk_live_...` / `mcp_...` (Programmatic API/MCP).
* **Tracing:** `x-correlation-id` (ULID minted at Gateway if absent, propagated across Node → RabbitMQ → Python AI → Postgres).
* **Idempotency:** `Idempotency-Key: <uuid>` required on purchases, plan approvals, MCP approval decisions, and payment mutations.
* **Pagination:** Keyset/cursor pagination (`?cursor=<ts_id>&limit=25`) on `invoices`, `audit_logs`, `spend_ledger`, and `chat_messages`.

---

## 2. System, Health & JWKS (`system.controller`)

| Method | Route | Handler / Action | Auth / Scope | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/health` | `system.healthCheck` | Public | Liveness & readiness probe (checks Postgres, Redis, RabbitMQ). |
| `GET` | `/v1/bots/:slug/ping` | `system.botPing` | Public | Verifies Gateway tenant/bot slug resolution. |
| `GET` | `/.well-known/jwks.json` | `auth.getJwks` | Public | Exposes RS256/EdDSA public keys for stateless JWT verification. |

---

## 3. Identity, Auth & Sessions (`auth.controller`)

| Method | Route | Handler / Action | Auth / Scope | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `POST` | `/v1/auth/register` | `auth.register` | Public | Creates user + optional tenant org (`users`, `tenants`, `tenant_memberships`). |
| `POST` | `/v1/auth/login` | `auth.login` | Public | Verifies Argon2id password; returns access JWT + refresh token (or MFA challenge). |
| `POST` | `/v1/auth/mfa/setup` | `auth.setupMfa` | Authenticated | Generates TOTP secret (`otplib`) and QR URI for `users.mfa_secret_enc`. |
| `POST` | `/v1/auth/mfa/verify` | `auth.verifyMfa` | Public / Pre-Auth | Verifies TOTP code and completes login session. |
| `POST` | `/v1/auth/refresh` | `auth.refreshToken` | Refresh Token | Rotates refresh token (`CALL sp_auth_rotate_refresh_token`) with theft reuse detection. |
| `POST` | `/v1/auth/logout` | `auth.logout` | Authenticated | Revokes current `user_sessions` and `refresh_tokens` family. |
| `GET` | `/v1/auth/me` | `auth.getProfile` | Authenticated | Returns current user profile, `is_super_admin`, and `tenant_memberships`. |
| `GET` | `/v1/auth/sessions` | `auth.listSessions` | Authenticated | Lists active login sessions (`user_sessions`). |
| `DELETE` | `/v1/auth/sessions/:sessionId` | `auth.revokeSession` | Authenticated | Revokes a specific active login session. |
| `POST` | `/v1/auth/invitations/accept` | `auth.acceptInvitation` | Authenticated | Accepts a team invite (`CALL sp_tenant_accept_team_invite`). |

---

## 4. Platform Super-Admin Layer (`/v1/super-admin/*`)

> **Guard:** Requires `is_super_admin === true` in verified JWT.

### A. Overview, Telemetry & DLQ (`superAdminTelemetry.controller`)
| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/super-admin/overview` | `superAdminTelemetry.getOverview` | Platform KPIs (active tenants, bots, 24h messages, P95 latency, infra health pills). |
| `GET` | `/v1/super-admin/telemetry/db` | `superAdminTelemetry.getDbTelemetry` | `pg_stat_statements` slow queries, PgBouncer `SHOW POOLS`, noisy-neighbor leaderboard. |
| `GET` | `/v1/super-admin/telemetry/dlq` | `superAdminTelemetry.listDlqMessages` | Inspects RabbitMQ Dead-Letter Queue (`*.dlq`) payloads & failure reasons. |
| `POST` | `/v1/super-admin/telemetry/dlq/:msgId/replay` | `superAdminTelemetry.replayDlqMessage` | Re-queues a failed DLQ message back to its worker exchange. |
| `DELETE` | `/v1/super-admin/telemetry/dlq/:msgId` | `superAdminTelemetry.discardDlqMessage` | Permanently discards a poison DLQ message. |

### B. Sales, Revenue & Plans Catalog (`superAdminSales.controller`)
| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/super-admin/sales/summary` | `superAdminSales.getSalesSummary` | MRR, ARR, NRR %, churn, gross margin (`mv_monthly_revenue`). |
| `GET` | `/v1/super-admin/sales/subscriptions` | `superAdminSales.listSubscriptions` | Cross-tenant `subscriptions` & `invoices` table (cursor-paginated). |
| `GET` | `/v1/super-admin/plans` | `superAdminSales.listPlans` | Lists all `plans` (public + custom Enterprise tiers). |
| `POST` | `/v1/super-admin/plans` | `superAdminSales.createPlan` | Creates a new commercial plan in `plans`. |
| `PATCH` | `/v1/super-admin/plans/:planId` | `superAdminSales.updatePlan` | Updates plan pricing, quotas, `is_public`, or `is_active`. |

### C. Tenant Fleet, Provisioning & Migrations (`superAdminTenants.controller`)
| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/super-admin/tenants` | `superAdminTenants.listTenants` | Directory of all `tenants` (`shared_rls` & `dedicated_db`, `schema_version`, status). |
| `POST` | `/v1/super-admin/tenants` | `superAdminTenants.onboardTenant` | Onboards a new tenant (`CALL sp_admin_onboard_tenant`). |
| `POST` | `/v1/super-admin/tenants/:tenantId/suspend` | `superAdminTenants.suspendTenant` | Quarantines tenant & invalidates Redis (`CALL sp_admin_suspend_or_restore_tenant`). |
| `POST` | `/v1/super-admin/tenants/:tenantId/restore` | `superAdminTenants.restoreTenant` | Restores suspended tenant (`CALL sp_admin_suspend_or_restore_tenant`). |
| `POST` | `/v1/super-admin/migrations/run` | `superAdminTenants.runRollingMigration` | Triggers advisory-locked rolling schema migration across `db_t_<ulid>` fleet. |
| `GET` | `/v1/super-admin/migrations/status` | `superAdminTenants.getMigrationStatus` | Reads `tenant_db_migrations` progress & failed DBs. |

### D. Plan & Infrastructure Requests Queue (`superAdminRequests.controller`)
| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/super-admin/requests` | `superAdminRequests.listRequests` | Lists pending `tenant_requests` (`plan_subscription`, `plan_change`, `dedicated_db_upgrade`, `quota_increase`). |
| `POST` | `/v1/super-admin/requests/:requestId/review` | `superAdminRequests.reviewRequest` | Approves or rejects a tenant request (`CALL sp_admin_review_tenant_request`). |

### E. Global Security & Audit Sweep (`superAdminSecurity.controller`)
| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/super-admin/security/blocked-attempts` | `superAdminSecurity.listBlockedAttempts` | Global `security_blocked_attempts` across all tenants/IPs. |
| `POST` | `/v1/super-admin/security/audit-sweep` | `superAdminSecurity.runAuditSweep` | Executes `SELECT * FROM fn_audit_verify_chain(...)` across partitions. |

---

## 5. Tenant Organization Portal (`/v1/tenant/*`)

> **Guard:** Requires valid JWT with `tenant_id` claim + Tenant RBAC role check.

### A. Tenant Executive Overview & Chatbot Fleet (`tenantFleet.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/tenant/overview` | `tenantFleet.getOverview` | All tenant roles | Purchased bots count, lifetime spend, pending requests count, 30d conversations. |
| `GET` | `/v1/tenant/chatbots` | `tenantFleet.listChatbots` | All tenant roles | Lists all `chatbots` owned by `JWT.tenant_id` with usage & status. |
| `POST` | `/v1/tenant/chatbots` | `tenantFleet.createChatbot` | `owner`, `admin` | Purchases & provisions a new chatbot (`CALL sp_tenant_create_chatbot`). |
| `PATCH` | `/v1/tenant/chatbots/:botId/status` | `tenantFleet.updateChatbotStatus` | `owner`, `admin` | Pauses, resumes, or sets maintenance mode on `chatbots`. |
| `DELETE` | `/v1/tenant/chatbots/:botId` | `tenantFleet.archiveChatbot` | `owner` | Archives a chatbot and cancels its `subscription_items` auto-renew. |

### B. Spend, Billing, Invoices & Plan Requests (`tenantBilling.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/tenant/billing/summary` | `tenantBilling.getSummary` | `owner`, `billing` | Lifetime spend, YTD, current cycle accrued, cost per bot (`mv_tenant_spend_summary`). |
| `GET` | `/v1/tenant/billing/invoices` | `tenantBilling.listInvoices` | `owner`, `billing` | Cursor-paginated `invoices` ledger. |
| `GET` | `/v1/tenant/billing/invoices/:invoiceId/pdf` | `tenantBilling.getInvoicePdf` | `owner`, `billing` | Returns presigned MinIO URL for invoice PDF. |
| `GET` | `/v1/tenant/billing/plans` | `tenantBilling.listAvailablePlans` | `owner`, `billing`, `admin` | Lists public `plans` + active `subscriptions` + `plan_history`. |
| `POST` | `/v1/tenant/billing/plan-requests` | `tenantBilling.requestPlanChange` | `owner`, `billing` | Submits a `plan_subscription` or `plan_change` into `tenant_requests` for Admin review. |
| `GET` | `/v1/tenant/billing/payment-methods` | `tenantBilling.listPaymentMethods` | `owner`, `billing` | Lists saved tokenized `payment_methods`. |
| `POST` | `/v1/tenant/billing/payment-methods` | `tenantBilling.addPaymentMethod` | `owner`, `billing` | Saves tokenized card/payment method & sets default. |
| `PATCH` | `/v1/tenant/billing/spend-cap` | `tenantBilling.updateSpendCap` | `owner`, `billing` | Updates `tenants.monthly_spend_cap_cents`. |
| `POST` | `/v1/billing/webhooks/gateway` | `tenantBilling.handlePaymentWebhook` | HMAC Signature | Verifies Stripe/Razorpay webhook & calls `sp_billing_record_payment_tx`. |

### C. Pending Requests & Human-in-the-Loop Approvals (`tenantRequests.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/tenant/requests` | `tenantRequests.listRequests` | `owner`, `admin`, `billing` | Lists outgoing `tenant_requests` & status timeline. |
| `POST` | `/v1/tenant/requests` | `tenantRequests.createRequest` | `owner`, `admin` | Submits `dedicated_db_upgrade`, `quota_increase`, `custom_domain_ssl`, `data_export`, or `support_ticket`. |
| `GET` | `/v1/tenant/approvals/mcp` | `tenantRequests.listMcpApprovals` | `owner`, `admin` | Lists paused `mcp_pending_approvals` awaiting human sign-off. |
| `POST` | `/v1/tenant/approvals/mcp/:approvalId/decide` | `tenantRequests.decideMcpApproval` | `owner`, `admin` | Approves/rejects MCP action (`CALL sp_tenant_decide_mcp_approval`, requires `Idempotency-Key`). |

### D. Team RBAC, API Keys, Security & Audit (`tenantSecurity.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/tenant/team` | `tenantSecurity.listTeam` | `owner`, `admin` | Lists `tenant_memberships` and pending `team_invitations`. |
| `POST` | `/v1/tenant/team/invitations` | `tenantSecurity.inviteMember` | `owner`, `admin` | Creates `team_invitations` and sends invite email. |
| `DELETE` | `/v1/tenant/team/invitations/:inviteId` | `tenantSecurity.revokeInvite` | `owner`, `admin` | Marks `team_invitations.status = 'revoked'`. |
| `PATCH` | `/v1/tenant/team/members/:userId/role` | `tenantSecurity.updateMemberRole` | `owner` | Updates member RBAC role in `tenant_memberships`. |
| `GET` | `/v1/tenant/api-keys` | `tenantSecurity.listApiKeys` | `owner`, `admin`, `developer` | Lists `api_keys` (prefix + metadata only). |
| `POST` | `/v1/tenant/api-keys` | `tenantSecurity.createApiKey` | `owner`, `admin`, `developer` | Generates scoped `sk_live_*` / `mcp_*` key (displays plaintext once). |
| `DELETE` | `/v1/tenant/api-keys/:keyId` | `tenantSecurity.revokeApiKey` | `owner`, `admin`, `developer` | Revokes key (`CALL sp_auth_revoke_api_key`). |
| `GET` | `/v1/tenant/security/blocked-attempts` | `tenantSecurity.listBlockedAttempts` | `owner`, `admin`, `developer` | Origin spoofing & blocked widget attempts for this tenant. |
| `GET` | `/v1/tenant/audit-logs` | `tenantSecurity.listAuditLogs` | `owner`, `admin`, `viewer` | Cursor-paginated `control_audit_logs` & Data-Plane `audit_logs`. |
| `POST` | `/v1/tenant/audit-logs/verify` | `tenantSecurity.verifyAuditChain` | `owner`, `admin` | Runs `fn_audit_verify_chain` cryptographic integrity proof. |

---

## 6. Per-Bot Admin Studio (`/v1/studio/bots/:botId/*`)

> **Guard:** Verifies `bot.tenant_id === JWT.tenant_id` before opening any Control-Plane or RLS Data-Plane transaction.

### A. Prompt, Design & Deployment Config (`studioConfig.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/studio/bots/:botId/config` | `studioConfig.getBotConfig` | `owner`, `admin`, `editor`, `developer`, `viewer` | Fetches `bot_configs`, active prompt, theme, formatting, and deployment URLs. |
| `PUT` | `/v1/studio/bots/:botId/design` | `studioConfig.updateDesignAndFormatting` | `owner`, `admin`, `editor` | Validates & saves `theme_jsonb` + `formatting_logic_jsonb` and invalidates Redis. |
| `GET` | `/v1/studio/bots/:botId/prompts` | `studioConfig.listPromptVersions` | `owner`, `admin`, `editor`, `viewer` | Lists immutable `prompt_versions` history. |
| `POST` | `/v1/studio/bots/:botId/prompts` | `studioConfig.publishPrompt` | `owner`, `admin`, `editor` | Publishes new prompt version (`CALL sp_tenant_publish_prompt_version`). |
| `POST` | `/v1/studio/bots/:botId/prompts/:versionId/rollback` | `studioConfig.rollbackPrompt` | `owner`, `admin` | Rolls back active prompt (`CALL sp_tenant_rollback_prompt`). |
| `PUT` | `/v1/studio/bots/:botId/deployment` | `studioConfig.updateDeployment` | `owner`, `admin`, `developer` | Updates `allowed_origins`, `custom_domain`, `visibility_mode`. |
| `POST` | `/v1/studio/bots/:botId/domain/verify` | `studioConfig.verifyCustomDomain` | `owner`, `admin`, `developer` | Verifies DNS `CNAME` + `TXT` record for custom domain SSL. |

### B. Knowledge Base & Hybrid RAG (`studioKnowledge.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/studio/bots/:botId/files` | `studioKnowledge.listFiles` | `owner`, `admin`, `editor`, `viewer` | Lists `knowledge_files` (`SET LOCAL app.tenant_id`). |
| `GET` | `/v1/studio/bots/:botId/files/stream` | `studioKnowledge.streamFileStatus` | `owner`, `admin`, `editor` | SSE stream of real-time ingestion status (`parsing -> indexed`) via Redis Pub/Sub. |
| `POST` | `/v1/studio/bots/:botId/files/presign` | `studioKnowledge.presignUpload` | `owner`, `admin`, `editor` | Checks quota & SHA-256 deduplication; returns MinIO presigned PUT URL. |
| `POST` | `/v1/studio/bots/:botId/files/:fileId/confirm` | `studioKnowledge.confirmUpload` | `owner`, `admin`, `editor` | Marks uploaded & inserts `KnowledgeFileUploaded` into `outbox_events`. |
| `POST` | `/v1/studio/bots/:botId/files/crawl-url` | `studioKnowledge.crawlUrl` | `owner`, `admin`, `editor` | Queues public help-center URL ingestion via `outbox_events`. |
| `GET` | `/v1/studio/bots/:botId/files/:fileId/chunks` | `studioKnowledge.listFileChunks` | `owner`, `admin`, `editor` | Inspects extracted `knowledge_chunks` (`page_number`, `token_count`, `content`). |
| `POST` | `/v1/studio/bots/:botId/search-test` | `studioKnowledge.testHybridSearch` | `owner`, `admin`, `editor`, `developer` | Live Hybrid RRF Search Simulator (proxies to Python AI / `fn_rag_hybrid_search_rrf`). |
| `DELETE` | `/v1/studio/bots/:botId/files/:fileId` | `studioKnowledge.deleteFile` | `owner`, `admin`, `editor` | Soft-deletes `knowledge_files` and purges `knowledge_chunks`. |

### C. MCP Tools & Bot Analytics (`studioMcpAndStats.controller`)
| Method | Route | Handler / Action | Allowed Roles | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/v1/studio/bots/:botId/mcp-tools` | `studioMcpAndStats.listMcpTools` | `owner`, `admin`, `developer` | Lists registered `tenant_mcp_tools`. |
| `POST` | `/v1/studio/bots/:botId/mcp-tools` | `studioMcpAndStats.createMcpTool` | `owner`, `admin`, `developer` | Registers external webhook tool (encrypts headers/HMAC secret). |
| `PUT` | `/v1/studio/bots/:botId/mcp-tools/:toolId` | `studioMcpAndStats.updateMcpTool` | `owner`, `admin`, `developer` | Updates tool schema, URL, timeout, or approval flag. |
| `POST` | `/v1/studio/bots/:botId/mcp-tools/:toolId/test` | `studioMcpAndStats.testMcpTool` | `owner`, `admin`, `developer` | Sandbox test execution with SSRF guard & HMAC signature check. |
| `DELETE` | `/v1/studio/bots/:botId/mcp-tools/:toolId` | `studioMcpAndStats.deleteMcpTool` | `owner`, `admin`, `developer` | Removes `tenant_mcp_tools` entry. |
| `GET` | `/v1/studio/bots/:botId/analytics` | `studioMcpAndStats.getBotAnalytics` | All tenant roles | Reads `daily_bot_metrics` (conversations, grounded %, CSAT, avg TTFT, MCP stats). |
| `GET` | `/v1/studio/bots/:botId/knowledge-gaps` | `studioMcpAndStats.listKnowledgeGaps` | `owner`, `admin`, `editor`, `viewer` | Queries `rag_evaluations` where `fallback_triggered = TRUE` or `user_rating = -1`. |

---

## 7. End-User UI, Hosted Chat & Embed Widget Layer (`/v1/public/*` & `/v1/bots/:slug/*`)

> **Guard:** Gateway verifies `Origin` against `bot.allowed_origins` + `x-bot-key` (`pk_live_*`) + Redis sliding-window rate limits. Blocked attempts call `sp_security_log_blocked_attempt`.

| Method | Route | Handler / Action | Purpose & Backing |
| :--- | :--- | :--- | :--- |
| `GET` | `/v1/public/bots/:slug/config` | `publicBot.getPublicConfig` | Origin-verified discovery handshake returning `theme_jsonb`, `formatting_logic_jsonb`, welcome banner, starter chips, and stream endpoint from Redis `TenantRuntimeBundle`. |
| `POST` | `/v1/bots/:slug/sessions` | `chat.createOrResumeSession` | Creates/resumes `chat_sessions` (`widget \| hosted_url \| api`). |
| `POST` | `/v1/bots/:slug/chat/stream` | `chat.streamMessage` | SSE streaming endpoint: Gateway authenticates & rate-limits → proxies to Python AI Orchestrator (`POST /internal/v1/chat/stream`). |
| `GET` | `/v1/bots/:slug/sessions/:sessionId/messages` | `chat.getSessionMessages` | Cursor-paginated `chat_messages` for the active session. |
| `POST` | `/v1/bots/:slug/messages/:messageId/feedback` | `chat.submitFeedback` | Records `👍 (1)` / `👎 (-1)` + optional comment in `rag_evaluations`. |

---

## 8. Internal AI & MCP Cluster Endpoints (Python FastAPI)

| Method | Route | Service | Auth | Purpose & Backing |
| :--- | :--- | :--- | :--- | :--- |
| `POST` | `/internal/v1/chat/stream` | `ai-orchestrator` | Internal HMAC | Hydrates `TenantRuntimeBundle` from Redis, rewrites query, runs LLM + MCP Client loop, streams `status`/`token`/`citation`/`approval_required`/`done` SSE events, calls `sp_chat_append_turn`. |
| `POST` | `/internal/v1/rag/embed-query` | `ai-orchestrator` | Internal HMAC | Embeds query text for the Admin Studio Live Hybrid Search Simulator. |
| `POST` | `/mcp` | `mcp-server` (`FastMCP`) | Internal HMAC or `mcp_*` key | Streamable HTTP MCP server exposing `search_company_knowledge`, `verify_citation`, `execute_tenant_webhook`, and `company://{slug}/*` resources under `svc_tenant_ro`. |
