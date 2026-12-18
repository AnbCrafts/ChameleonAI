# ChameleonAI — Backend Layer Specifications (`BackendLayerSpecifications`)

> **Document Purpose:** Complete architectural and functional specification for the **ChameleonAI Backend Microservices & Database Layer**. It defines every backend service, its responsibilities, inter-service communication contracts, reliability patterns, PostgreSQL internals, and the exact backend tech stack.
> **Companion Document:** The separate AI, RAG, and MCP Server layer is specified in [05-ai-layer-specifications.md](file:///D:/Anubhaw/Projects/ChameleonAI/docs/05-ai-layer-specifications.md).

---

## 1. Backend Microservice Architecture & Service Boundaries

ChameleonAI separates **Core Platform Backend Services** (Node.js + TypeScript) from the **AI Runtime & Ingestion Cluster** (separate AI Server). Every service owns its domain state, communicates over well-defined HTTP/gRPC or RabbitMQ contracts, and never reaches directly into another service's private tables.

```text
                       [Admin Studio]   [Tenant Portal]   [Widget / Hosted Chat]
                              │                │                    │
                              └────────────────┼────────────────────┘
                                               ▼
┌──────────────────────────────────────────────────────────────────────────────────────┐
│ 1. API GATEWAY SERVICE (Node.js + Fastify)                                           │
│ • Subdomain / Slug / API-Key Tenant Resolution • Dynamic Per-Tenant CORS Allowlist   │
│ • RS256/EdDSA JWT (JWKS) Verification • Redis Sliding-Window Rate Limiting           │
│ • x-correlation-id Injection • SSE Streaming Proxy to AI Server                      │
└───────┬──────────────────┬───────────────────────┬──────────────────┬────────────────┘
        │                  │                       │                  │
        ▼                  ▼                       ▼                  ▼ (Internal HTTP/SSE)
┌───────────────┐  ┌───────────────┐       ┌───────────────┐  ┌────────────────────────┐
│ 2. IDENTITY & │  │ 3. CONTROL    │       │ 4. BILLING &  │  │ SEPARATE AI SERVER     │
│    AUTH SVC   │  │    PLANE &    │       │    METERING   │  │ (05-ai-layer-specs.md) │
│ • Users/RBAC  │  │    PROVISION  │       │    SERVICE    │  │ • AI Chat Orchestrator │
│ • Argon2id    │  │ • Bot Configs │       │ • Plans/Addons│  │ • RAG Ingestion Worker │
│ • JWKS + Keys │  │ • DB Provision│       │ • Spend Ledger│  │ • ChameleonAI MCP Srv  │
│ • Refresh Rot.│  │ • Requests    │       │ • Invoices    │  └───────────▲────────────┘
└───────┬───────┘  │ • Outbox Tbl  │       └───────┬───────┘              │
        │          └───────┬───────┘               │                      │
        │                  │                       │                      │
        │                  ▼ (SKIP LOCKED / NOTIFY)│                      │
        │          ┌───────────────┐               │                      │
        │          │ 5. OUTBOX     │               │                      │
        │          │    RELAY &    │───────────────┴──────────────────────┘
        │          │    AUDIT SVC  │  (RabbitMQ Topic Exchange + DLX/DLQ)
        │          └───────┬───────┘
        ▼                  ▼
┌──────────────────────────────────────────────────────────────────────────────────────┐
│ DATA, POOLING & INFRASTRUCTURE LAYER                                                 │
│ • PgBouncer (Transaction Pooling, * Wildcard Dynamic DB Routing)                     │
│ • PostgreSQL 17 (pgvector, pgcrypto, pg_trgm, btree_gist, pg_stat_statements)        │
│   ├── platform_control_db (auth, tenants, bots, billing, requests, outbox)           │
│   ├── shared_data_plane_db (RLS-isolated standard tenants + partitions)              │
│   └── db_t_<ulid> (dedicated Enterprise tenant DBs cloned from tenant_template_db)   │
│ • Redis 7 (Runtime Bundle cache, rate limits, PubSub) • MinIO (S3) • RabbitMQ        │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Backend Services & Functionalities

### Service 1: API Gateway & Edge Router (`services/api-gateway`)
The single public entry point for Admin Studio, Tenant Portal, Embeddable Widgets, Hosted Chat apps, and external API/MCP callers.

* **Dynamic Tenant & Bot Resolution:**
  * Resolves `<slug>` from Host subdomain (`acme-support.api.chameleonai.dev` / `acme-support.localhost`), custom CNAME domain (`help.acme.com`), route parameter (`/v1/bots/:slug/...`), or `x-api-key` / `x-bot-key`.
  * Fetches `TenantRuntimeBundle` (`{ tenantId, botId, dbRoutingMode, dbName, allowedOrigins, status, rateLimitTier }`) from **Redis** (`<2ms`, fallback to Control Plane on cache miss).
* **Origin-Locked Anti-Spoofing & Dynamic CORS:**
  * Rejects public widget/chat requests if `Origin` / `Referer` is missing from `bot.allowed_origins` (blocks competitors from stealing embed snippets).
  * Logs blocked origin attempts asynchronously for the Security Monitor.
* **Authentication & Authorization:**
  * Validates Admin/Tenant **RS256/EdDSA JWTs** locally using cached public keys from Identity Service's `/.well-known/jwks.json` (zero network round-trip per request).
  * Validates `pk_live_*` public widget keys and `sk_*` / `mcp_*` hashed API keys.
* **Rate Limiting & Resilience:**
  * Distributed **Redis Lua Token-Bucket / Sliding-Window** rate limiters per IP, per `tenant_id`, and per `bot_id` (returns `429 Too Many Requests` with `Retry-After`).
  * Injects `x-correlation-id` (UUIDv7) on every request, enforces strict request body size limits & Zod envelope validation, and wraps downstream calls with timeouts + circuit breakers.
* **SSE Proxy:** Streams real-time responses from the AI Orchestrator Server back to client browsers cleanly with heartbeat keep-alives and disconnect propagation.

---

### Service 2: Identity & Auth Service (`services/identity-service`)
Owns authentication, RBAC authorization, asymmetric signing keys, and API credentials.

* **User & Multi-Role RBAC Management:**
  * Supports Platform Super-Admin (`platform_super_admin`) and 6 Tenant roles (`tenant_owner`, `tenant_admin`, `tenant_billing`, `tenant_developer`, `tenant_editor`, `tenant_viewer`).
  * Password hashing using **Argon2id** + optional TOTP MFA for owner/admin accounts.
* **Stateless Access JWT + Stateful Refresh Token Rotation:**
  * Issues short-lived (10–15 min) **RS256/EdDSA** access tokens containing `{ sub, tenant_id, role, jti }` and publishes public keys at `/.well-known/jwks.json`.
  * Stores refresh tokens hashed in PostgreSQL (`refresh_tokens` with `family_id`, `replaced_by`, `revoked_at`).
  * **Token Reuse Detection:** If a previously rotated refresh token is presented again (indicating theft), the entire `family_id` is immediately revoked in an ACID transaction.
* **Scoped API & MCP Key Lifecycle:**
  * Generates keys formatted as `sk_live_<prefix>_<random>` or `mcp_<prefix>_<random>`.
  * Stores only the searchable `prefix` + **SHA-256 hash**, scopes (`chat:write`, `mcp:read`, `knowledge:write`), expiry, and `last_used_at`—never plaintext secrets.
* **Team Invitations:** Emits signed single-use invite tokens with expiry (`7 days`) and role assignment.

---

### Service 3: Control Plane, Provisioning & Requests Service (`services/control-plane-service`)
The central source of truth for tenant configuration, multi-bot lifecycle, dynamic DB provisioning, pending requests, and file orchestration.

* **Multi-Bot Registry & Config Management:**
  * CRUD for `tenants` and `chatbots` (1:N ownership), immutable `slug` enforcement, public widget key rotation, and custom domain (`CNAME` + `TXT`) DNS verification jobs.
  * **Concrete Prompt Versioning:** Saves every edit to `prompt_versions` (immutable version number, diff metadata, author), supporting instant rollback and optional `editor -> admin` publish approval.
  * **Design & Formatting Config:** Validates `theme_json` (colors, fonts, radius, dark mode) and `formatting_logic` (`rich_markdown | structured_cards | concise_bullets`, maxWords, citations) with shared **Zod schemas**, persists to `bot_configs`, and publishes a Redis cache invalidation event.
* **Dynamic Database Provisioner (`dedicated_db` Tier):**
  * Runs under least-privilege `svc_provisioner` role (`CREATEDB`, **not** `SUPERUSER`).
  * Generates safe surrogate DB names (`db_t_<ulid>`), validates via strict regex (`/^db_t_[a-z0-9]{16,32}$/`), and quotes identifiers with `pg-format` (`%I`) to eliminate DDL SQL injection.
  * Executes instant clone: `CREATE DATABASE db_t_... TEMPLATE tenant_template_db OWNER svc_tenant_owner;` and applies per-DB noisy-neighbor caps (`statement_timeout = '5000'`, `lock_timeout = '2000'`, `work_mem = '16MB'`).
* **Rolling Schema Migration Orchestrator:**
  * Tracks `schema_version` and `migration_status` per tenant DB in `platform_control_db`.
  * Applies forward-compatible SQL migrations across existing dedicated DBs in bounded concurrent batches using PostgreSQL **Advisory Locks** (`pg_try_advisory_lock`) so no two runners collide.
* **Pending Requests & Human-in-the-Loop Approvals Engine:**
  * Manages `tenant_requests` (Dedicated DB upgrades, quota increases, custom domain SSL checks, GDPR exports, support tickets) with state machine transitions.
  * Manages `mcp_pending_approvals` (pauses high-risk MCP tool calls until a Tenant Admin clicks `Approve` or `Reject`, guarded by `Idempotency-Key` headers).
* **Knowledge File Orchestration:**
  * Checks quota (`max_files`, `max_storage_mb`), computes/checks SHA-256 deduplication, issues **MinIO presigned PUT URLs** (so heavy files upload directly to object storage without blocking Node API threads), records `knowledge_files` metadata, and inserts `KnowledgeFileUploaded` into `outbox_events` in the same ACID transaction.

---

### Service 4: Billing, Metering & Sales Service (`services/billing-service`)
Handles commercial subscriptions, per-chatbot add-ons, metered token/storage usage, invoices, and Super-Admin revenue analytics.

* **Subscriptions & Purchased Bot Add-ons:**
  * Tracks active plans (`Starter`, `Growth`, `Enterprise Dedicated DB`), per-bot base fees, and add-on line items (`subscriptions`, `subscription_items`).
* **Idempotent Usage Metering:**
  * Consumes `ChatCompleted` and `KnowledgeIndexed` usage events from RabbitMQ (`processed_events` `ON CONFLICT DO NOTHING`) and records token/storage debits in an append-only `spend_ledger`.
* **Invoice Generation & Payment Webhooks:**
  * Generates monthly/cycle invoices combining base fees + metered overages, verifies Stripe/payment gateway webhooks via HMAC signatures, updates `invoices`, and triggers soft/hard spend-cap alerts (`80%`, `100%`).
* **Sales & Spend Analytics Views:**
  * Maintains `daily_tenant_metrics` rollups and refreshes `mv_monthly_revenue` (Super-Admin MRR/ARR/Churn/Margin) and `mv_tenant_spend_summary` (Tenant lifetime & per-bot spend) via `REFRESH MATERIALIZED VIEW CONCURRENTLY`.

---

### Service 5: Outbox Relay, Audit & Telemetry Service (`services/audit-outbox-service`)
Guarantees reliable event delivery, tamper-evident audit trails, and PostgreSQL/queue observability.

* **Transactional Outbox Relay:**
  * Watches `outbox_events` (`LISTEN/NOTIFY` + periodic fallback poll using `SELECT ... FOR UPDATE SKIP LOCKED`) and publishes reliably to RabbitMQ with `x-correlation-id` and retry counters.
  * Guarantees zero dual-write inconsistencies between PostgreSQL commits and RabbitMQ messages.
* **Tamper-Evident Audit Writer & Verifier:**
  * Appends security/config/chat provenance events into hash-chained `audit_logs` (`pgcrypto` SHA-256 over `prev_hash || tenant_id || actor || action || payload || created_at`).
  * Protected by a `BEFORE UPDATE OR DELETE` PostgreSQL trigger that raises an exception on tampering attempts.
  * Exposes `POST /audit/verify` to walk partitions sequentially and cryptographically prove chain integrity.
* **Infrastructure Telemetry Collector:**
  * Queries `pg_stat_statements` (slow query fingerprints), `pg_database_size()`, PgBouncer `SHOW POOLS`, and RabbitMQ Management API (queue & DLQ depth) for the Super-Admin Telemetry Console—plus supports DLQ message inspection and replay.

---

## 3. Database & Infrastructure Layer Deep-Dive

### A. PostgreSQL 17 Architecture (Tiered Tenancy)
1. **`platform_control_db`:** Tenants, users, RBAC, `chatbots`, `bot_configs`, `prompt_versions`, `api_keys`, `subscriptions`, `invoices`, `spend_ledger`, `tenant_requests`, `mcp_pending_approvals`, `outbox_events`.
2. **`shared_data_plane_db` (Default Core Tier):** Stores `knowledge_files`, `knowledge_chunks`, `chat_sessions`, `chat_messages`, `rag_evaluations`, and `audit_logs` for all standard tenants—isolated by **strict Row-Level Security (RLS)** (`app.tenant_id`, `app.visibility_scope`) and composite `(tenant_id, bot_id, ...)` indexes.
3. **`tenant_template_db` → `db_t_<ulid>` (Enterprise Dedicated Tier):** Identical Data-Plane schema pre-loaded with extensions (`vector`, `pgcrypto`, `pg_trgm`, `btree_gist`) cloned in milliseconds for isolated Enterprise bots.

### B. Security, Roles & Connection Pooling
* **4 Least-Privilege Roles (Zero Superuser in App Code):**
  * `svc_control_rw`: Control Plane tables only.
  * `svc_provisioner`: `CREATEDB` privilege only (for cloning `tenant_template_db`).
  * `svc_tenant_rw`: Data-Plane inserts/updates (RAG ingestion worker, chat logger).
  * `svc_tenant_ro`: **`SELECT`-only** role used exclusively by RAG retrieval & MCP read tools—preventing SQL mutation even under prompt injection.
* **Two-Layer Connection Pooling:**
  * **PgBouncer (`transaction` mode):** Configured with wildcard `* = host=postgres port=5432` so dynamically provisioned `db_t_<ulid>` databases route automatically with bounded real Postgres connections.
  * **Node.js `TenantPoolManager` (`lru-cache`):** Caps hot `pg.Pool` instances per replica (e.g., max `50` pools, `max: 3` connections each), cleanly calling `pool.end()` on eviction.
  * *Transaction Rule:* Every Data-Plane query runs inside `BEGIN; SET LOCAL app.tenant_id = '...'; ... COMMIT;` to prevent state leaks across PgBouncer transaction pooling.

### C. Indexing, Partitioning & Optimization Strategy
* **Indexing:** `HNSW` (`pgvector`) for cosine similarity, `GIN` (`tsvector` + `pg_trgm`) for keyword/fuzzy matches, partial B-Tree (`WHERE status = 'active' AND deleted_at IS NULL`), covering indexes (`INCLUDE`), and `BRIN` on append-only `chat_messages(created_at)`.
* **Partitioning:** Monthly declarative `RANGE` partitioning on `audit_logs` and `chat_messages` for fast partition pruning and instant retention drops without vacuum bloat.
* **Observability:** `pg_stat_statements` + documented `EXPLAIN (ANALYZE, BUFFERS)` query plans.

### D. Messaging, Caching & Storage
* **RabbitMQ (with DLX/DLQ):** Exchanges `chameleon.events` (ingestion, billing, notifications) with automatic dead-letter routing (`*.dlq`) after max retries.
* **Redis 7:** `TenantRuntimeBundle` cache (invalidated via Pub/Sub on config save), distributed rate-limit buckets, and SSE progress channels.
* **MinIO (S3-Compatible):** Stores raw uploaded PDFs/DOCX/avatars under `tenants/{tenant_id}/bots/{bot_id}/...`; Postgres stores only metadata, SHA-256 checksums, and chunk vectors.

---

## 4. Complete Backend & Database Tech Stack

| Component | Technology / Package | Used For |
| :--- | :--- | :--- |
| **Monorepo & Contracts** | **pnpm workspaces + Turborepo + Zod** | Shared TypeScript types, API DTOs, event payloads, and theme schemas (`@chameleon/contracts`). |
| **Backend Services** | **Node.js 22 LTS + TypeScript + Fastify** | High-throughput REST APIs, API Gateway, SSE streaming proxy, and webhook ingestion. |
| **SQL & Query Builder** | **`pg` (node-postgres) + Kysely + `pg-format`** | Type-safe parameterized SQL, explicit `BEGIN`/`SET LOCAL` RLS transactions, CTEs, and safe DDL quoting—without ORM bloat. |
| **DB Migrations** | **`node-pg-migrate` / Custom Advisory-Lock Runner** | Versioned SQL migrations across Control Plane, Shared Data Plane, and dynamic `db_t_<ulid>` fleet. |
| **Database & Pooling** | **PostgreSQL 17 + PgBouncer + `lru-cache`** | Relational core, RLS, `pgvector`, `pgcrypto`, partitioning, and wildcard transaction pooling. |
| **Auth & Crypto** | **`jose` (RS256/EdDSA JWT + JWKS) + `argon2`** | Stateless Gateway verification, key rotation, password hashing, and HMAC webhook signing. |
| **Cache & Broker** | **Redis 7 (`ioredis`) + RabbitMQ (`amqplib`)** | Runtime bundle caching, rate limiting, Outbox publishing, retries, and DLQ handling. |
| **Object Storage** | **MinIO (`@aws-sdk/client-s3` + presigner)** | Direct browser-to-S3 file uploads and worker downloads via presigned URLs. |
| **Logging & Testing** | **Pino + Vitest + Supertest + Docker Compose** | Correlation-ID JSON logging, RLS cross-tenant leak tests, idempotency tests, and local cluster orchestration. |
