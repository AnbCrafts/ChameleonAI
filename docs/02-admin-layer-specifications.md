# ChameleonAI — Admin Layer Specifications (`AdminLayerSpecifications`)

> **Document Purpose:** Complete architectural, functional, and UI/content specification for the **ChameleonAI Admin Layer** (Layer 1). It defines both admin personas (**Platform Super-Admin** and **Tenant Company Admin**), every screen, KPI, sales/statistical/informational module, backend API integration, PostgreSQL data source, and security control.

---

## 1. Admin Layer Architecture & Role Separation

Because ChameleonAI is a multi-tenant B2B SaaS platform, the Admin Layer is split into **two strictly isolated portals** served from the same React SPA (`apps/admin-studio`) with role-gated routes and API scopes:

1. **Platform Super-Admin Console (`/super-admin/*`)**
   * **Who uses it:** ChameleonAI platform operators / owners.
   * **Purpose:** Manage all client companies (tenants), sales/MRR/subscriptions, global infrastructure health, dynamic PostgreSQL database provisioning, schema migrations, and cross-tenant noisy-neighbor monitoring.
   * **Access Scope:** Control Plane DB (`platform_control_db`) + Infrastructure Telemetry (`pg_stat_statements`, PgBouncer, RabbitMQ DLQ). **Cannot** read private tenant chat content or raw documents unless explicitly authorized via audited support workflows.

2. **Tenant Company Admin Studio (`/studio/*`)**
   * **Who uses it:** Each client company's Admins (`tenant_owner`, `tenant_admin`, `tenant_editor`, `tenant_viewer`).
   * **Purpose:** Configure their own company's chatbot—company info, concrete backend system prompt, knowledge base files (RAG), visual design & response formatting, `allowed_origins`, MCP webhook tools, API/MCP keys, analytics, billing, and tamper-evident audit verification.
   * **Access Scope:** Strictly bound to a single `tenant_id` via RS256/EdDSA JWT claims + PostgreSQL **RLS** / dedicated tenant DB routing.

### Technical Stack & Data Flow (Admin Layer)

```text
┌───────────────────────────────────────────────────────────────────────────┐
│ React 19 + Vite SPA (apps/admin-studio)                                   │
│ • Tailwind CSS + Shadcn/UI primitives + Recharts/Tremor for stats/sales   │
│ • TanStack Query (caching, optimistic updates, polling/SSE invalidation)  │
│ • React Hook Form + Zod (shared schemas from @chameleon/contracts)        │
└──────────────────────────────┬────────────────────────────────────────────┘
                               │ HTTPS (Bearer RS256 JWT) + SSE (live status)
                               ▼
┌───────────────────────────────────────────────────────────────────────────┐
│ API Gateway (Fastify)                                                     │
│ • Verifies JWT via JWKS, injects tenant_id + role + x-correlation-id      │
│ • Enforces Admin RBAC & Sliding-Window Rate Limits (Redis)                │
└──────────┬───────────────────────────────┬───────────────────────────────┘
           │                               │
           ▼                               ▼
┌────────────────────────────┐   ┌─────────────────────────────────────────┐
│ Control Plane Service      │   │ Telemetry & Audit Read Endpoints        │
│ • Tenant CRUD, Plans/Sales │   │ • Materialized Views (Sales & Stats)    │
│ • Prompt & Theme Configs   │   │ • Tenant DB Stats / Audit Chain Proof   │
│ • MinIO Presigned URLs     │   │ • pg_stat_statements / PgBouncer Stats  │
│ • Outbox -> RabbitMQ       │   └─────────────────────────────────────────┘
└────────────────────────────┘
```

---

## 2. Part A — Platform Super-Admin Console (UI & Content Spec)

### A1. Overall Executive Overview (`/super-admin/overview`)
High-level operational pulse of the entire ChameleonAI platform.

* **Top KPI Summary Cards (with % delta vs. previous 30d):**
  * **Total Active Tenants** (breakdown: Active vs. Trial vs. Suspended)
  * **Total Deployed Chatbots** (Hosted URLs + Active Embedded Widgets)
  * **Total Messages Processed (24h / 30d)** & **Active Concurrent SSE Streams**
  * **Platform Uptime & Global P95 Chat Latency** (e.g., `99.98%` / `840ms`)
* **Infrastructure & Microservice Health Strip:**
  * Live status pills (`healthy | degraded | down`) for: **PostgreSQL Primary**, **PgBouncer**, **Redis**, **RabbitMQ** (showing queued vs. **DLQ depth**), **MinIO**, and **LLM Provider Circuit Breakers** (OpenAI / Gemini / Ollama).
* **Live Platform Activity & Alert Feed:**
  * Recent tenant signups, dedicated DB provisioning events, migration completions, spiked rate-limits, and DLQ ingestion failures.

### A2. Sales, Revenue & Subscription Analytics (`/super-admin/sales`)
Full commercial visibility across all tenant companies.

* **Sales & Revenue KPIs:**
  * **MRR (Monthly Recurring Revenue)** & **ARR (Annual Recurring Revenue)**
  * **Net Revenue Retention (NRR %)** & **Logo Churn Rate (%)**
  * **ARPU (Average Revenue Per Tenant)**
  * **Usage/Overage Revenue (30d):** Extra income from token overages, vector storage above quota, and dedicated DB add-ons.
* **Charts & Breakdowns:**
  * **MRR Growth Waterfall Chart:** New MRR + Expansion MRR − Contraction − Churned MRR (monthly).
  * **Revenue by Plan Tier (Donut/Bar):**
    * *Starter (`shared_rls`)* — e.g., $29/mo
    * *Growth (`shared_rls` + MCP tools)* — e.g., $99/mo
    * *Enterprise (`dedicated_db` Silo + SLA)* — e.g., $499/mo+
  * **Trial-to-Paid Conversion Funnel:** Signed Up → Uploaded ≥1 File → Embedded Widget → Converted to Paid.
  * **LLM Cost vs. Gross Margin Tracker:** Revenue billed vs. actual LLM/embedding API cost per tier (identifies unprofitable heavy users).
* **Subscriptions & Invoices Table:**
  * Columns: `Tenant Name`, `Plan Tier`, `Tenancy Mode`, `Billing Cycle`, `MRR`, `Token Usage %`, `Payment Status (paid | past_due | trialing)`, `Renewal Date`, `Actions (View Invoice / Adjust Quota)`.

### A3. Tenant Fleet, Provisioning & Migration Manager (`/super-admin/tenants`)
Central lifecycle control for every company on the platform.

* **Tenant Directory Table:**
  * Search & filter by `slug`, `status`, `tenancy_mode (shared_rls | dedicated_db)`, `schema_version`, or `plan`.
  * Columns: `Company Name`, `Slug & Subdomain`, `Tenancy Mode`, `DB Identifier (shared or db_t_<ulid>)`, `Schema Version`, `Storage Used`, `Status`, `Quick Actions`.
* **Provisioning & Lifecycle Controls:**
  * **Create Tenant Wizard:** Onboard company, select `shared_rls` vs. `dedicated_db` (triggers `CREATE DATABASE ... TEMPLATE tenant_template_db`), assign initial quotas.
  * **Tier Upgrade Action:** Promote a tenant from `shared_rls` → `dedicated_db` (export tenant RLS slice → provision DB → switch Redis routing).
  * **Rolling Schema Migration Console:** Shows current target schema version (e.g., `v14`), count of migrated vs. pending/failed tenant DBs, advisory-lock status, and **"Run Rolling Migration"** / **"Retry Failed"** triggers.
  * **Quarantine / Suspend Tenant:** Instantly revokes Redis `TenantRuntimeBundle` & blocks Gateway access within milliseconds.

### A4. Platform-Wide Statistical & Database Telemetry (`/super-admin/telemetry`)
Deep PostgreSQL and microservice observability to catch noisy neighbors and optimize performance.

* **Noisy-Neighbor & Resource Leaderboard:**
  * Top 10 tenants by: **DB Size (`pg_database_size` / row count)**, **Vector Chunk Count**, **Requests/Min (RPM)**, **Token Burn**, and **Average Query Latency**.
* **PostgreSQL Internals Panel:**
  * **PgBouncer Pool Metrics:** Active server connections, waiting clients, pool saturation % across `platform_control_db`, `shared_data_plane_db`, and hot `db_t_*` pools.
  * **Top Slow Queries (`pg_stat_statements`):** Query fingerprint, calls, mean/max execution time, shared buffer hits vs. reads.
  * **Partition & Vacuum Health:** Monthly `audit_logs` / `chat_messages` partition sizes and dead-tuple ratios.
* **Async Pipeline & DLQ Inspector:**
  * RabbitMQ message throughput (published vs. acked vs. retried), **Dead-Letter Queue (DLQ)** payload inspector with one-click **Replay** or **Discard** buttons.

### A5. Global Security & Authenticity Monitor (`/super-admin/security`)
* Blocked widget spoofing attempts (invalid `Origin` / bad `public_widget_key` by IP/domain).
* Rate-limit & abuse triggers per IP/tenant.
* Global **Audit Hash-Chain Integrity Sweep** status (nightly job verifying zero tampered rows across audit partitions).

---

## 3. Part B — Tenant Company Admin Studio (UI & Content Spec)

This is the dashboard each client company's Admin logs into (e.g., **Acme Corp's Admin**).

### B1. Overall Chatbot Command Center (`/studio/overview`)
The landing page giving the company admin an immediate snapshot of their bot's readiness, live links, and health.

* **Bot Readiness Checklist (for new tenants):**
  1. Company Info & System Prompt configured ✅
  2. At least 1 Knowledge File indexed ✅
  3. Brand Theme & Formatting customized ✅
  4. Allowed Origins (`CORS`) set & Widget embedded ✅
* **Live Deployment & Status Strip:**
  * Bot Status Badge: `Live` / `Draft` / `Paused` (with Maintenance Mode toggle)
  * **Hosted Chat URL** (with copy & "Open Live Bot" button)
  * **Backend API Endpoint** & **MCP Server Endpoint** (copyable)
* **Overall KPI Cards (7d / 30d toggle):**
  * **Total Conversations** & **Total User Messages**
  * **Grounded Resolution Rate (%)** *(answered from company docs vs. fallback)*
  * **User Satisfaction (CSAT %)** *(thumbs up / total ratings)*
  * **Avg First-Token Latency (TTFT)**
  * **Quota Meters:** Tokens used (`142k / 500k`), Storage used (`48 MB / 500 MB`), Indexed Chunks (`3,420 / 25,000`).

### B2. Statistical & AI Performance Analytics (`/studio/analytics`)
Detailed quantitative insights so the company understands how end-users interact with their bot and where knowledge is missing.

* **Traffic & Engagement Charts:**
  * Conversations & Messages over time (Hourly / Daily / Weekly).
  * Traffic by Channel breakdown: **Embedded Widget** vs. **Hosted Chat URL** vs. **Direct API / MCP**.
  * Peak usage hours heatmap & average messages per session.
* **RAG & AI Quality Metrics:**
  * **Ground-Truth Coverage:** % of answers backed by ≥1 verified citation vs. % triggering out-of-scope fallback.
  * **Citation Engagement:** Most-frequently cited documents & pages.
  * **Knowledge Gap Report (Actionable Table):** Lists real user questions that scored *below* the similarity threshold or received thumbs-down feedback—letting the admin click **"Upload Answer / Add FAQ"** directly to fix gaps!
  * **MCP Tool Execution Stats:** Success/error rates and avg latency for each tenant webhook tool (e.g., `check_order_status`: 98.4% success, 210ms).
* **Token & Cost Breakdown:**
  * Daily embedding tokens vs. input/output chat tokens, broken down by LLM model.

### B3. Informational — Company Profile & Concrete Prompt Studio (`/studio/prompt`)
Where the admin defines the chatbot's identity, rules, and concrete backend system prompt.

* **Structured Company Information Form:**
  * Company Name, Industry, Support Email/URL, Business Hours, Brand Voice (`Formal | Friendly | Technical | Concise`), Primary Language(s).
* **Concrete System Prompt Editor:**
  * Rich prompt editor with variable placeholders (`{{company_name}}`, `{{support_email}}`, `{{current_date}}`) and **Live Token Counter**.
  * **Behavior & Safety Guardrails:**
    * *Strict Grounding Mode* (`ON/OFF`): Answer *only* from indexed company files; never use general knowledge if confidence < threshold.
    * *Fallback Message:* Exact reply when no matching context exists.
    * *Forbidden Topics / Competitors List:* Words or topics the bot must politely decline.
    * *PII Redaction Toggle:* Mask emails/phones/cards before logging chat messages.
* **Prompt Version History & Rollback:**
  * Every save creates an immutable prompt version (`v1`, `v2`, `v3...`) with diff view, author, timestamp, and one-click **Rollback** (logged in the hash-chained audit trail).

### B4. Informational — Knowledge Base & RAG File Manager (`/studio/knowledge`)
Where the admin uploads and manages the documents that ground the chatbot.

* **Upload Sources:**
  * Drag-and-drop file uploader (**PDF, DOCX, TXT, Markdown, CSV/FAQ JSON**) using direct MinIO presigned URLs.
  * Website/Docs URL Crawler (ingest public help-center URLs) & Quick Manual FAQ snippet creator.
* **Document Inventory Table:**
  * Columns: `File Name`, `SHA-256 Checksum (short)` *(shows duplicate detection)*, `Visibility Scope` (**`public`** for external widget users vs. **`internal_only`** enforced by Postgres RLS for authenticated employees!), `Chunk Count`, `File Size`, `Pipeline Status`, `Last Indexed`, `Actions`.
  * **Real-Time Pipeline Status Badges (via SSE/polling):** `uploading` → `queued` → `parsing` → `chunking` → `embedding` → `indexed` (or `failed` with exact error reason & **Retry** button).
* **Chunk & Retrieval Inspector Drawer:**
  * Clicking any file opens its exact extracted chunks (`chunk_index`, `page_number`, `token_count`, `tsvector` keywords) so the admin can verify parsing quality and test a **Live Hybrid Search Query Simulator** (shows exact Vector Score, Full-Text Score, and final RRF Rank!).

### B5. Informational — White-Label Design & Formatting Studio (`/studio/design`)
Split-screen **Visual Customizer + Live Interactive Chat Preview** (every change updates the right-hand preview widget in real time).

* **Visual Theme Controls (saved as validated JSONB → CSS Custom Properties):**
  * **Colors:** Primary brand color, secondary accent, header background, user bubble color, bot bubble color, canvas background, text colors.
  * **Typography:** Font family selector (Inter, Roboto, Poppins, JetBrains Mono, or custom Google Font URL) + base font size.
  * **Layout & Geometry:** Border radius (`sharp | rounded | pill`), widget position (`bottom-right | bottom-left`), launcher icon/avatar upload, Dark/Light/System mode, custom header title & welcome banner, "Powered by ChameleonAI" badge toggle (plan-gated).
* **Response Formatting Logic Controls:**
  * **Output Style:** `rich_markdown` | `structured_cards` | `concise_bullets` | `executive_summary`
  * **Length & Structure:** Max words/sentences cap, mandatory bulleted steps for how-to queries, table formatting preference.
  * **Citations & UX:** Show/hide clickable source citation pills, starter quick-reply chips (up to 4 preset questions), show typing indicator, feedback buttons (`👍/👎`).

### B6. Informational — Deployment, URLs, Allowed Origins & API Keys (`/studio/deploy`)
Everything needed to connect the bot to the company's website, apps, or external MCP clients.

* **Generated Endpoints Panel:**
  * **Hosted Standalone Chat URL:** `https://<slug>.chat.chameleonai.dev` (plus optional Custom Domain CNAME setup wizard + DNS verification status).
  * **Tenant Backend Chat API URL:** `https://<slug>.api.chameleonai.dev/v1/chat/stream`
  * **Tenant MCP Server Endpoint:** `https://<slug>.mcp.chameleonai.dev/mcp`
* **Embed Code Generator (Tabs):**
  * Plain HTML `<script>` snippet (`data-bot-slug`, `data-bot-key`)
  * `<iframe>` snippet
  * React / Next.js component snippet
* **Security — Allowed Origins (`CORS` Anti-Spoofing):**
  * Editable allowlist (`https://acme.com`, `https://shop.acme.com`, `http://localhost:5173` for dev). Explains clearly that requests from unlisted domains are rejected at the API Gateway.
* **API & MCP Key Management:**
  * Create scoped keys (`chat_public`, `backend_rw`, `mcp_readonly`), displays prefix only (`sk_acme_7f3a...`), one-time secret modal on creation, expiry date, last-used timestamp, instant **Revoke / Rotate**.

### B7. MCP Tools & External Backend Integrations (`/studio/mcp-tools`)
Lets the company connect their chatbot to *live actions* in their own backend via **Model Context Protocol**.

* **Configured Tools List:**
  * Example: `check_order_status` → `POST https://api.acme.com/bot/orders`
  * Fields: Tool Name, Description (read by the LLM to decide when to invoke), Target Endpoint URL, HTTP Method, JSON Schema for input parameters, Custom Headers / **HMAC Signing Secret** (encrypted at rest), Timeout (ms), Access Mode (`read_only` vs. `requires_user_confirmation`).
* **Built-In Platform MCP Tools (Toggleable):**
  * `search_company_knowledge` (Hybrid RAG), `verify_citation` (provenance check).
* **Live MCP Tool Sandbox:**
  * Admin can enter sample JSON args and click **"Test Tool Execution"** to verify response payload, latency, and HMAC signature before enabling it for the chatbot.

### B8. Security, Authenticity & Audit Verification (`/studio/audit`)
Proves data integrity, compliance, and access accountability.

* **Tamper-Evident Audit Log Explorer:**
  * Filter by `Actor`, `Event Type` (`PROMPT_UPDATED`, `FILE_INDEXED`, `THEME_CHANGED`, `API_KEY_CREATED`, `CHAT_EXECUTED`), and `Date Range`.
  * Each chat audit row links to **Provenance Snapshot**: exact `prompt_version`, `retrieved_chunk_ids`, and `row_hash`.
* **"Verify Audit Chain Integrity" Live Action:**
  * Runs a backend SQL/cryptographic check across the hash-chained `audit_logs` (`row_hash == sha256(prev_hash || payload)`), displaying a cryptographic verification badge (`Verified: 12,480 consecutive rows intact` or highlighting any broken link!).
* **Team & RBAC Management:**
  * Invite company team members, assign roles (`Owner | Admin | Prompt Editor | Read-Only Analyst`), view active sessions.

### B9. Billing, Plan & Usage (`/studio/billing`)
* Current subscription tier (`Starter | Growth | Enterprise Dedicated DB`), next billing date, payment method summary.
* Detailed usage meters (Tokens, Storage, Knowledge Files, MCP Calls) with soft-limit alert thresholds (`80%`, `95%`).
* Invoice history table (PDF download) & self-serve plan upgrade/downgrade.

---

## 4. Mapping UI Modules to Backend & PostgreSQL Sources

To keep the Admin UI fast even with millions of chat messages and chunks, **statistical and sales charts must never run heavy `COUNT(*)` / `SUM()` scans on live transactional tables on every page load.**

| Admin UI Section | API Source | PostgreSQL / Infra Backing Strategy |
| :--- | :--- | :--- |
| **Super-Admin Sales & MRR** | `GET /v1/super-admin/sales/summary` | `platform_control_db.subscriptions`, `invoices`, `usage_records` + `mv_monthly_revenue` (`REFRESH MATERIALIZED VIEW CONCURRENTLY`). |
| **Super-Admin Telemetry** | `GET /v1/super-admin/telemetry/db` | `pg_stat_statements`, `pg_database_size()`, PgBouncer `SHOW POOLS`, RabbitMQ Management API. |
| **Tenant Overall & Analytics** | `GET /v1/studio/analytics` | Partitioned `chat_messages` / `rag_evaluations` rolled up hourly into `daily_tenant_metrics` summary table + `mv_knowledge_gaps`. |
| **Prompt & Theme Studio** | `PUT /v1/studio/config` | Writes to `platform_control_db.bot_configs` + `prompt_versions` → Outbox/PubSub invalidates Redis `TenantRuntimeBundle`. |
| **Knowledge Base Manager** | `POST /v1/studio/files/presign` & `GET /v1/studio/files` | Presigned MinIO URL → `knowledge_files` (`status`, `sha256`, `visibility`) + `knowledge_chunks` (RLS-scoped). |
| **Audit Chain Verifier** | `POST /v1/studio/audit/verify` | Scans tenant's `audit_logs` partitions in order, recomputing `pgcrypto` `digest(...)` against `prev_hash`. |

---

## 5. Non-Functional & Security Requirements for the Admin Layer

1. **Zero Client-Side Trust:** Hiding a button in React is UX, not security. Every Admin endpoint verifies JWT signature, `role`, and `tenant_id` at the API Gateway *and* sets `SET LOCAL app.tenant_id` / `app.user_role` in PostgreSQL.
2. **Real-Time UX Without Polling Spam:** File indexing progress uses **Server-Sent Events (SSE)** or scoped TanStack Query intervals (`refetchInterval` active only while files are in `queued | parsing | embedding` states).
3. **Keyset (Cursor) Pagination:** Audit logs, chat transcripts, and invoice tables use cursor pagination (`WHERE (created_at, id) < ($1, $2)`) instead of slow `OFFSET` queries.
4. **Secret Handling:** API keys, widget secrets, and MCP HMAC secrets are **hashed (SHA-256 / Argon2id)** or **envelope-encrypted** before storage; plaintext secrets are displayed **once** upon generation and never returned by `GET` APIs.
5. **Live Preview Sandboxing:** The Design Studio's live chat preview renders inside a scoped container / shadow root so custom tenant fonts or CSS variables never break the Admin Studio's own layout.
