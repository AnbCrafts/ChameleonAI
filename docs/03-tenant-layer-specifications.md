# ChameleonAI — Tenant Layer Specifications (`TenantLayerSpecifications`)

> **Document Purpose:** Complete architectural, functional, and UI/content specification for the **ChameleonAI Tenant Customer Portal** (the client company workspace). While [02-admin-layer-specifications.md](file:///D:/Anubhaw/Projects/ChameleonAI/docs/02-admin-layer-specifications.md) covers platform-level operations and bot-studio configuration internals, this document specifies **everything a Tenant Company logs in to view and manage**—including **chatbots purchased, total money spent, pending requests & approvals, per-bot usage, billing, team access, and security audits**.

---

## 1. Tenant Layer Role & Multi-Bot Ownership Model

In ChameleonAI, **one Tenant (Client Company)** is an organization account (e.g., *Acme Corp*) that can **purchase, configure, and operate multiple isolated chatbots** (e.g., `acme-support` for public customers, `acme-sales` for lead capture, `acme-hr` for internal employees).

* **Portal URL:** `https://app.chameleonai.dev/tenant/*` *(local dev: `http://localhost:5173/tenant/*`)*
* **Who Logs In (Tenant RBAC Roles):**
  * `tenant_owner` — Full ownership: billing, purchasing bots, approving requests, deleting bots, RBAC.
  * `tenant_admin` — Manages bots, prompts, knowledge files, CORS origins, MCP tools, and internal approvals.
  * `tenant_billing` — Views spend, invoices, subscriptions, and payment methods (no access to chat transcripts/prompts).
  * `tenant_developer` — Manages API keys, MCP endpoints, webhook tools, and embed snippets.
  * `tenant_editor` — Edits prompts/knowledge drafts (changes may require approval if workflow guardrails are enabled).
  * `tenant_viewer` — Read-only access to analytics and reports.

### Backend Integration Architecture

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ React 19 Tenant Portal (apps/tenant-portal)                                │
│ • Fleet Overview, Spend & Invoices, Pending Requests Center, Bot Studio    │
│ • TanStack Query + SSE live notifications (provisioning & approval updates)│
└──────────────────────────────────┬─────────────────────────────────────────┘
                                   │ HTTPS (RS256 JWT: tenant_id + role)
                                   ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ API Gateway (Fastify)                                                      │
│ • Validates JWT via JWKS, enforces Tenant RBAC & rate limits               │
│ • Rejects any path/body tenant_id mismatch against JWT tenant_id           │
└───────────────┬──────────────────────────────┬─────────────────────────────┘
                │                              │
                ▼                              ▼
┌───────────────────────────────┐  ┌─────────────────────────────────────────┐
│ Control Plane & Billing Svc   │  │ Tenant Data-Plane Read APIs             │
│ (platform_control_db)         │  │ (shared_rls OR db_t_<ulid>)             │
│ • Purchased Chatbots Registry │  │ • Per-bot analytics & Knowledge Gaps    │
│ • Spend Ledger & Invoices     │  │ • Knowledge files & chunks              │
│ • Tenant Requests & Approvals │  │ • Hash-chained audit log verification   │
│ • Outbox -> Provisioning/MCP  │  └─────────────────────────────────────────┘
└───────────────────────────────┘
```

---

## 2. UI Modules & Content Specification

### T1. Tenant Executive Overview (`/tenant/overview`)
The landing dashboard summarizing the company's entire ChameleonAI footprint at a glance.

* **Top Summary KPI Cards:**
  * **Chatbots Purchased / Active:** e.g., `3 Active / 4 Purchased Slots` (shows breakdown: `2 Public`, `1 Internal-Only`).
  * **Total Money Spent (All-Time):** e.g., `$4,820.00` (with sub-label: `Current Month Cycle: $318.40 projected`).
  * **Pending Requests:** e.g., `4 Pending` (clickable badge splitting `2 Platform Requests` and `2 Internal Approvals`).
  * **Total Conversations (30d):** Aggregate across all owned bots + `% Grounded Resolution Rate` + `Avg CSAT`.
* **Purchased Chatbots Quick-Grid:**
  * Cards for each chatbot owned by the tenant showing:
    * Bot Name, Avatar & Slug (`acme-support`)
    * Status Badge (`Live | Provisioning | Paused | Draft`)
    * Isolation Tier Badge (`Shared RLS` or `Dedicated DB: db_t_...`)
    * Hosted URL & Embed status (`2 allowed origins`)
    * 30d Messages & Token Quota Bar (`84k / 200k`)
    * Quick buttons: `Manage Bot`, `Open Live Chat`, `Pause/Resume`.
* **Action Required & Recent Activity Feed:**
  * Urgent banners (e.g., *"Invoice #INV-1042 due in 3 days"*, *"Custom domain `help.acme.com` DNS TXT check pending"*, *"1 MCP tool action awaiting your approval"*).

---

### T2. Chatbots Purchased & Fleet Management (`/tenant/chatbots`)
Dedicated view for managing every chatbot the company has purchased, subscribed to, or requested.

* **Purchased Chatbots Inventory Table:**
  * Columns:
    * `Chatbot Name & ID` (`bot_01jf...`)
    * `Slug / Hosted Frontend URL` (`https://acme-support.chat.chameleonai.dev`)
    * `Backend API Endpoint` (`https://acme-support.api.chameleonai.dev/v1/chat`)
    * `MCP Endpoint` (`https://acme-support.mcp.chameleonai.dev/mcp`)
    * `Plan / Add-on Tier` (`Growth Bot` / `Enterprise Dedicated DB`)
    * `Monthly Base Price` (`$99/mo`)
    * `Visibility Mode` (`public_widget | internal_rls | api_only`)
    * `Knowledge Files / Indexed Chunks` (`24 files / 4,180 chunks`)
    * `Monthly Usage` (`12,450 msgs | $18.20 overage`)
    * `Status` (`active | provisioning | suspended | archived`)
    * `Actions` (`Configure Studio`, `Duplicate Config`, `Upgrade Tier`, `Pause / Delete`).
* **"Purchase / Add New Chatbot" Modal & Flow:**
  1. Choose Chatbot Purpose & Visibility (`Public Customer Widget` vs. `Internal Employee Bot`).
  2. Choose Slug (`acme-hr`) & Isolation Tier (`Standard RLS` vs. `Enterprise Dedicated DB`).
  3. Preview itemized pricing impact (`+$99/mo base + optional $150/mo dedicated DB`).
  4. Confirm purchase → creates subscription item + emits `BotProvisionRequested` via Outbox → shows live provisioning progress in **Pending Requests**.

---

### T3. Financial Overview, Total Money Spent & Billing (`/tenant/billing`)
Complete financial transparency for `tenant_owner` and `tenant_billing` roles.

* **Financial KPI Cards:**
  * **Total Money Spent (Lifetime):** Cumulative settled payments across all invoices (`$4,820.00`).
  * **Year-to-Date (YTD) Spend:** Total spent in the current calendar year.
  * **Current Cycle Accrued Spend:** Base monthly subscriptions (`$297.00`) + metered usage to date (`$41.60` tokens/storage) + projected end-of-month total.
  * **Available Credits / Prepaid Balance:** Any promotional or enterprise prepaid credits remaining.
* **Spend Analytics & Charts:**
  * **Monthly Spend History (Stacked Bar Chart — 12 Months):** Breaks each month's spend into:
    1. *Chatbot Base Plans*
    2. *Dedicated DB / Isolation Add-ons*
    3. *LLM Token Overages*
    4. *Extra Vector Storage & Ingestion*
  * **Cost Attribution by Chatbot (Donut / Table):** Shows exact dollar spend per bot (`acme-support: $210.40`, `acme-sales: $89.20`, `acme-hr: $39.00`) so the company knows which bot drives ROI vs. cost.
* **Active Subscriptions & Purchased Items List:**
  * Line-by-line breakdown of every active bot license, seat, and add-on, renewal date, and auto-renew toggle.
* **Invoices & Payment History Ledger:**
  * Searchable, cursor-paginated table: `Invoice #`, `Billing Period`, `Item Summary`, `Subtotal`, `Tax`, `Total Amount`, `Payment Method (Visa •••• 4242)`, `Status (paid | open | past_due | failed | refunded)`, `Actions (Download PDF / Retry Payment)`.
* **Budget Guardrails & Payment Settings:**
  * Configure **Monthly Spend Cap / Soft Alerts** (e.g., email alert at 80%, auto-throttle or notify at 100%).
  * Manage Billing Email, Company Legal Address, Tax/GST/VAT ID, and Payment Methods.

---

### T4. Pending Requests & Approvals Center (`/tenant/requests`)
A unified workflow inbox tracking every **pending outgoing request** (from the tenant to ChameleonAI) and **pending incoming approval** (waiting on the tenant's own admins).

#### Tab A: Outgoing Platform & Provisioning Requests
Requests initiated by the company that are awaiting async infrastructure execution or Platform Super-Admin review:
* **Dedicated DB Provisioning Requests:** e.g., upgrading `acme-hr` from `shared_rls` to `dedicated_db` (`status: queued → creating_db → migrating_data → verifying_rls → completed`).
* **Quota & Rate-Limit Increase Requests:** Requesting higher RPM, extra storage (`+50 GB`), or higher token caps (`status: under_review | approved | rejected`, showing reviewer notes).
* **Custom Domain (`CNAME` & SSL) Verification Requests:** Shows required DNS `CNAME` + `TXT` verification token, last check timestamp, SSL cert status (`pending_dns | issuing_tls | active`), and **"Re-Verify DNS Now"** button.
* **Plan Change / Bot Cancellation / Data Export (GDPR) Requests:** Tracks scheduled downgrades or full DB export archive generation (`ready_for_download`).
* **Platform Support Tickets:** Open tickets raised to ChameleonAI support with status & SLA timer.

#### Tab B: Internal Tenant Approvals (Human-in-the-Loop)
Actions waiting for `tenant_owner` or `tenant_admin` sign-off inside the company:
* **MCP High-Risk Tool Proposals (`mcp_pending_approvals`):**
  * When an end-user chat triggers an MCP tool flagged `requires_human_approval` (e.g., `issue_refund`, `update_crm_record`, `create_enterprise_quote`), execution pauses and lands here!
  * Displays: `Bot Name`, `Session ID`, `Tool Name`, `Exact JSON Arguments`, `Triggering User Message + Citations`, `Expires At`.
  * Actions: **`Approve & Execute`** or **`Reject with Reason`** (both recorded in the hash-chained audit log).
* **Prompt & Knowledge Governance Approvals:**
  * If approval workflow is enabled, edits to production system prompts or promoting a document from `internal_only` → `public` submitted by a `tenant_editor` wait here for `tenant_admin` diff-review & publish.
* **Pending Team Invitations:**
  * Invited emails, assigned RBAC role, sent timestamp, expiry (`7 days`), with **`Resend Invite`** and **`Revoke`** buttons.

#### Request Detail Drawer (Common to All Requests)
Clicking any row opens a timeline drawer showing: `Request ID`, `Correlation ID`, `Current Stepper State`, `Submitted By`, `Payload / Diff`, and `Immutable Status History`.

---

### T5. Per-Bot Configuration Studio (`/tenant/chatbots/:botId/*`)
Clicking **`Manage Bot`** on any purchased chatbot opens its dedicated configuration workspace (detailed further in `02-admin-layer-specifications.md` Part B):
1. **Company Info & Concrete Backend Prompt:** System prompt editor, variables, strict grounding toggle, version history & rollback.
2. **Knowledge Base (RAG):** MinIO presigned file uploads, SHA-256 deduplication, `public` vs. `internal_only` RLS visibility, SSE indexing status, chunk inspector & Hybrid RRF search tester.
3. **Design & Formatting Customizer:** Brand colors, typography/fonts, border radius, dark/light mode, response formatting rules (`rich_markdown | structured_cards | concise_bullets`), live preview.
4. **Deployment, URLs & `allowed_origins`:** Hosted URL, Embed `<script>`, Backend API URL, CORS allowlist, and per-bot public widget keys.
5. **MCP Tools & External Webhooks:** Custom backend API connections with JSON Schema + HMAC secrets + sandbox tester.

---

### T6. Tenant-Wide Statistical Analytics & Knowledge Gaps (`/tenant/analytics`)
Cross-bot and per-bot intelligence dashboard (filterable by `All Chatbots` or specific `botId` + date range):
* **Engagement Stats:** Total conversations, unique end-users, avg messages/session, channel breakdown (`Widget` vs. `Hosted URL` vs. `API/MCP`).
* **Performance & Latency:** Time-to-First-Token (TTFT P50/P95), MCP tool latency, error rate.
* **AI Grounding & Quality:** % Grounded answers vs. Fallback rate, Citation click rate, CSAT (`👍 / 👎` ratio).
* **Knowledge Gap Queue:** Ranked list of real user queries that yielded low RAG similarity scores, with one-click **"Create FAQ / Upload Doc for Bot"** action.

---

### T7. Security, Authenticity, Audit & Team RBAC (`/tenant/security`)
* **Tamper-Evident Audit Log Explorer:** Tracks every sensitive tenant action (`BOT_PURCHASED`, `INVOICE_PAID`, `REQUEST_APPROVED`, `MCP_TOOL_EXECUTED`, `PROMPT_PUBLISHED`, `API_KEY_REVOKED`, `CHAT_GENERATED`).
* **Live Hash-Chain Integrity Verifier:** Runs `pgcrypto` SHA-256 continuity verification across the tenant's `audit_logs` and displays cryptographic proof (`Verified N consecutive entries`).
* **Origin Spoofing & Blocked Attempts Log:** Shows unauthorized domains that tried to load the tenant's widget/API and were blocked by the Gateway.
* **Organization API/MCP Keys & Team RBAC:** Manage org-level vs. bot-level keys, invite team members, assign roles, and view active login sessions.

---

## 3. PostgreSQL & Service Backing Strategy for the Tenant Layer

| Tenant Portal Module | Primary Data Store | Key Tables / Mechanisms |
| :--- | :--- | :--- |
| **Purchased Chatbots** | `platform_control_db` | `chatbots` (`id`, `tenant_id`, `slug`, `tier`, `db_routing_mode`, `status`, `monthly_price_cents`), `bot_configs`. |
| **Total Money Spent & Billing** | `platform_control_db` | `subscriptions`, `invoices`, `spend_ledger` (append-only billing events), `usage_rollups_daily`, `mv_tenant_spend_summary` (`REFRESH CONCURRENTLY`). |
| **Pending Requests & Approvals** | `platform_control_db` + Tenant Data Plane | `tenant_requests` (provisioning, quota, DNS, support), `mcp_pending_approvals` (with `expires_at` + `status`), `team_invitations`, backed by `outbox_events`. |
| **Per-Bot Analytics & Gaps** | Data Plane (`shared_rls` or `db_t_<ulid>`) | Partitioned `chat_sessions`, `chat_messages`, `rag_evaluations` rolled up into `daily_bot_metrics` (scoped by `tenant_id` + `bot_id` + RLS). |
| **Audit & Integrity Proof** | Data Plane + Control Plane | Hash-chained `audit_logs` (`prev_hash`, `row_hash`, `BEFORE UPDATE/DELETE` immutability trigger). |

---

## 4. Security & UX Guardrails Specific to the Tenant Layer

1. **Strict Tenant & Bot Scoping:** Every API call validates `JWT.tenant_id` and verifies `bot.tenant_id === JWT.tenant_id` before issuing `SET LOCAL app.tenant_id` in PostgreSQL.
2. **Role-Segmented Visibility:** `tenant_billing` users can inspect invoices and spend per bot without gaining access to confidential HR/support chat transcripts; `tenant_editor` users cannot view or rotate billing/API secrets.
3. **Idempotent Purchases & Approvals:** Clicking "Purchase Bot" or "Approve MCP Action" twice sends an **idempotency key** (`Idempotency-Key` header stored with `ON CONFLICT DO NOTHING`) so double-clicks never double-charge or double-execute a webhook.
4. **Live Request State Updates:** Long-running requests (dedicated DB creation, DNS/SSL issuance, PDF indexing) stream state transitions to the React UI via **SSE** driven by Outbox/Redis PubSub events.
