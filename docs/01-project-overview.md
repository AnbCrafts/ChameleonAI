# ChameleonAI — Project Overview & Architectural Specification

> **Document Purpose:** This is the canonical "Source of Truth" overview for **ChameleonAI**. It defines what we are building, the business problem, the architectural solution, every technical concept covered, all system layers, and the exact tech stack so this specification can be carried seamlessly across design and implementation sessions.

---

## 1. What We Are Building & What It Is For

**ChameleonAI** is an industry-grade, **Multi-Tenant White-Label AI Chatbot Platform-as-a-Service (PaaS)**.

It enables a platform provider to onboard multiple client companies (**Tenants**). Each company's **Admin** gets an isolated control studio to configure, ground, style, and deploy their own AI assistant onto their websites or internal platforms—without writing AI or database infrastructure code.

Once configured, each tenant receives:
1. **Isolated Knowledge & Memory:** Company documents (PDF, DOCX, Markdown, URLs) indexed in PostgreSQL using **RAG (Retrieval-Augmented Generation)**—never shared or leaked across tenants.
2. **Concrete Backend Prompt & Guardrails:** Company profile, domain rules, tone, and fallback behavior enforced server-side.
3. **Custom Design & Response Formatting:** Custom brand colors, fonts, border radius, dark/light themes, avatar, and structured response formatting rules (e.g., concise bullets, structured cards, citation badges) configured live from the Admin Dashboard.
4. **Dedicated Endpoints & Embeddable Interfaces:** Tenant-scoped API routes (`https://<tenant>.api.chameleonai.dev/v1/...`), a hosted standalone chat URL (`https://<tenant>.chat.chameleonai.dev`), and an embeddable white-label **React Chat Widget** (`<script>` / SDK) locked to the tenant's allowed domains.
5. **Standardized AI Tooling via MCP:** A tenant-scoped **Model Context Protocol (MCP)** Server exposing company knowledge, formatting rules, and configured external webhook tools to both the ChameleonAI runtime and external MCP clients (e.g., Claude, Cursor, Antigravity).

---

## 2. The Problem Statement

Modern businesses want AI assistants trained on their private company knowledge and styled to match their brand, but building and operating them securely introduces five major engineering failures:

1. **Cross-Tenant Data Leakage Risk:** Naive SaaS apps rely solely on application-level `WHERE tenant_id = ?` filters. One missed filter in a backend route or vector search query can leak Tenant A's confidential HR/legal/customer data into Tenant B's chat response.
2. **Unverified & Hallucinated AI Responses:** Generic LLMs guess answers when they lack company context, and standard vector-only search misses exact product codes, policy numbers, or acronyms—with no proof of *which* document produced an answer.
3. **Rigid Branding & Formatting:** Most chatbot tools force a generic chat bubble and plain-text walls, failing to match the host company's design system (fonts, colors, card layouts, response structure).
4. **Widget Spoofing & Untrusted Audit Trails:** Without origin verification and immutable logging, attackers can steal a tenant's embed key to burn their AI quota from unauthorized sites, and admins lack tamper-evident logs showing what prompt/data generated a specific answer.
5. **Ad-Hoc AI-to-Tool Glue Code:** Integrating chatbots with company APIs (order lookup, ticket creation, CRM checks) usually produces brittle, one-off custom integrations instead of a standardized, permission-scoped protocol.

---

## 3. The Solution

**ChameleonAI** solves these problems by combining **PostgreSQL-enforced isolation**, **event-driven Microservices**, **Hybrid RAG**, and **MCP**:

* **Defense-in-Depth Tenant Isolation (Tiered Tenancy Model):**
  * **Default Core Tier (Shared Data-Plane DB + Strict PostgreSQL RLS):** Enforces tenant boundaries *inside PostgreSQL* via Row-Level Security (`SET LOCAL app.tenant_id`), read-only retrieval DB roles, and tenant-scoped indexes—allowing us to deeply master RLS, composite/partial indexing, partitioning, and query planning.
  * **Enterprise Silo Tier (Dynamic DB-per-Tenant):** Supports dynamic provisioning of dedicated PostgreSQL databases (`CREATE DATABASE db_t_<ulid> TEMPLATE tenant_template_db`) routed through **PgBouncer wildcard (`*`) pooling**, a **bounded LRU Pool Registry**, and a **Control-Plane Migration Orchestrator**.
  * *Why this hybrid architecture?* It provides clean **Control Plane vs. Data Plane** separation while avoiding both single-point-of-failure app filtering and uncontrolled connection-pool crashes.
* **Grounded Hybrid RAG + Provenance:** Combines dense semantic vector search (`pgvector` HNSW) with sparse full-text/fuzzy search (`GIN` `tsvector` + `pg_trgm`) using **Reciprocal Rank Fusion (RRF)** in SQL, returning verifiable `chunk_id` and page citations.
* **White-Label Theme & Formatting Engine:** Stores a strictly validated **Zod Design & Formatting Config** per tenant, cached in Redis and applied at runtime via CSS custom properties and schema-driven React message renderers.
* **Cryptographic Authenticity & Tamper-Evident Logs:** Protects widget embeds with origin-locked signed tokens (HMAC/JWT + CORS allowlists) and records chat/knowledge provenance in an append-only, **hash-chained PostgreSQL audit log**.
* **MCP-First Tool & Context Layer:** Decouples the LLM orchestrator from internal tools/resources using a Zero-Trust **MCP Server** that propagates tenant identity and runs retrieval queries under a read-only Postgres role.

---

## 4. Concepts to Learn & Apply (Theory → Practice)

### A. Advanced PostgreSQL & SQL Mastery
| Category | Concept | Practical Implementation in ChameleonAI |
| :--- | :--- | :--- |
| **Security** | Row-Level Security (RLS) | Policies on shared tenant tables using `current_setting('app.tenant_id', true)::uuid` set via `SET LOCAL` inside request transactions. |
| **Security** | Least-Privilege DB Roles | 4 distinct roles: `svc_control_rw` (control DB), `svc_provisioner` (`CREATEDB`, non-superuser), `svc_tenant_rw` (ingestion/logging), `svc_tenant_ro` (`SELECT`-only for RAG & MCP reads). |
| **Authenticity** | Hash-Chained Immutable Audit Logs | `pgcrypto` SHA-256 chaining (`row_hash = digest(prev_hash \|\| actor \|\| payload \|\| ts, 'sha256')`) + `BEFORE UPDATE OR DELETE` trigger blocking modifications. |
| **Authenticity** | File & Request Integrity | SHA-256 content checksums for file deduplication; signed widget tokens + domain allowlist verification; idempotency keys (`ON CONFLICT DO NOTHING`). |
| **Indexing** | Multi-Index Hybrid Search | `pgvector` **HNSW** index for embeddings + **GIN** (`tsvector` + `pg_trgm`) for exact keywords/typos + partial B-Tree indexes (`WHERE status = 'active'`). |
| **Indexing** | Time-Series & Covering Indexes | **BRIN** indexes on append-only `chat_messages(created_at)`; covering indexes (`INCLUDE`) for index-only session lookups. |
| **Optimization** | Single-SQL Hybrid Ranking | Combining Vector rank + Full-Text rank via **Reciprocal Rank Fusion (RRF)** inside a single PostgreSQL CTE. |
| **Optimization** | Partitioning & Query Tuning | Declarative monthly `RANGE` partitioning on `audit_logs` / `chat_messages`; `EXPLAIN (ANALYZE, BUFFERS)` benchmarks; `pg_stat_statements`; per-DB `statement_timeout` & `work_mem` caps. |
| **Scaling** | Connection Pooling | **PgBouncer** in `transaction` pooling mode (`*` wildcard routing) + Node.js bounded **LRU Pool Registry** for dynamic tenant DBs. |

### B. Microservices & Distributed Systems
* **Control Plane vs. Data Plane Separation:** Platform metadata, billing/quotas, themes, and routing live in the Control Plane; documents, embeddings, chat history, and audit trails live in the Data Plane.
* **Database-per-Service & No Cross-DB Joins:** Services own their schemas/databases; runtime config is synced via **Redis cache** + events so query paths never join across DB boundaries.
* **Transactional Outbox Pattern:** Prevents dual-write bugs (e.g., saving a file record in Postgres while failing to publish to RabbitMQ) by writing events into an `outbox_events` table in the *same ACID transaction*.
* **Async Reliability:** Idempotent consumers (`processed_events` table), exponential backoff retries, **Dead-Letter Queues (DLQ)** for corrupted PDFs, and circuit breakers around external LLM providers.
* **Edge & Observability:** API Gateway tenant resolution (subdomain/slug/API key), distributed `x-correlation-id` propagation across HTTP/MQ/MCP/SQL, structured logging (`Pino`), and stateless **RS256/EdDSA JWT + JWKS** auth with **Refresh Token Rotation**.

### C. AI, RAG & Model Context Protocol (MCP)
* **RAG vs. Fine-Tuning:** Why dynamic enterprise knowledge relies on chunking, embedding, hybrid retrieval, and grounded prompting rather than retraining model weights.
* **Chunking & Metadata Filtering:** Section/header-aware document chunking with JSONB metadata (`doc_title`, `page`, `visibility: 'public' | 'internal'`).
* **MCP Primitives:**
  * **Tools:** `search_company_knowledge`, `verify_audit_proof`, `execute_tenant_webhook` (tenant-configured REST actions).
  * **Resources:** `company://{slug}/profile`, `company://{slug}/formatting-rules`, `doc://{file_id}/chunk/{chunk_id}`.
  * **Prompts:** Versioned, tenant-specific system prompt templates.
* **Confused-Deputy Prevention:** MCP Server validates the incoming scoped token, binds the request to a single `tenant_id`, and executes SQL strictly through `svc_tenant_ro`.

---

## 5. Layers of the Project

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ LAYER 1: Admin Studio UI (React + Vite)                                      │
│ • Tenant onboarding, RBAC, knowledge file manager & indexing status          │
│ • System Prompt Editor, Custom Design Studio (fonts/colors/formatting),      │
│   Embed Script & Subdomain URL generator, Audit Chain Verifier               │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │
┌───────────────────────────────────┼──────────────────────────────────────────┐
│ LAYER 2: End-User Presentation    │ (React Standalone App + Embed Widget)    │
│ • Hosted: https://<slug>.chat.chameleonai.dev (dev: <slug>.localhost)        │
│ • Embed:  Lightweight shadow-DOM / isolated React widget script              │
│ • Applies dynamic CSS variables + schema-driven formatting (cards/markdown)  │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │ HTTPS / SSE (Origin-Verified)
                                    ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│ LAYER 3: API Gateway & Edge Layer (Node.js + Fastify)                        │
│ • Resolves tenant from subdomain / slug / x-api-key                          │
│ • Enforces per-tenant CORS allowlist, Redis rate-limiting, JWT/JWKS check    │
│ • Injects x-correlation-id and routes to internal microservices              │
└──────────┬────────────────────────┬───────────────────────────┬──────────────┘
           │                        │                           │
           ▼                        ▼                           ▼
┌──────────────────────┐ ┌──────────────────────┐ ┌────────────────────────────┐
│ LAYER 4A:            │ │ LAYER 4B:            │ │ LAYER 4C:                  │
│ Identity & Auth Svc  │ │ Control Plane &      │ │ Chat Runtime & AI          │
│ • Platform Admins    │ │ Provisioning Svc     │ │ Orchestrator Service       │
│ • Tenant RBAC        │ │ • Tenant Registry    │ │ • Reads Redis Runtime      │
│ • RS256 JWT + JWKS   │ │ • Theme/Prompt JSONB │ │   Bundle (prompt + theme)  │
│ • Refresh Rotation   │ │ • Dynamic DB Prov.   │ │ • Runs LLM + MCP Client    │
└──────────────────────┘ │ • Migration Runner   │ │ • Streams SSE + Citations  │
                         │ • Outbox Publisher   │ │ • Writes Hash-Chain Audit  │
                         └──────────┬───────────┘ └─────────────┬──────────────┘
                                    │ Outbox -> RabbitMQ        │ MCP (Streamable HTTP)
                                    ▼                           ▼
                         ┌──────────────────────┐ ┌────────────────────────────┐
                         │ LAYER 4D:            │ │ LAYER 5:                   │
                         │ RAG Ingestion Worker │ │ ChameleonAI MCP Server     │
                         │ • Idempotent consume │ │ • Tools, Resources, Prompts│
                         │ • PDF/DOCX parse     │ │ • Tenant-Scoped Auth       │
                         │ • Chunk + Embed      │ │ • Read-only DB queries     │
                         │ • DLQ on failure     │ │ • External MCP access      │
                         └──────────┬───────────┘ └─────────────┬──────────────┘
                                    │                           │
                                    ▼                           ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│ LAYER 6: Data, Pooling & Infrastructure Layer                                │
│ • PostgreSQL 17 (pgvector, pgcrypto, pg_trgm, pg_stat_statements)            │
│   ├── platform_control_db (tenants, configs, auth, outbox)                   │
│   ├── shared_data_plane_db (RLS-isolated default tenants)                    │
│   └── db_t_<ulid> (optional Enterprise dedicated DBs via tenant_template_db)  │
│ • PgBouncer (transaction pooling, * wildcard routing) + Node LRU Pool Cache  │
│ • Redis (Runtime config cache, rate limits) • RabbitMQ (events/DLQ) • MinIO  │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 6. Complete Tech Stack & Rationale

| Layer | Technology Choice | Why This Choice (Production Rationale) |
| :--- | :--- | :--- |
| **Monorepo** | **pnpm workspaces + Turborepo** | Shares strict TypeScript types and Zod schemas (`@chameleon/contracts`) across Gateway, Services, MCP Server, and React apps. |
| **Backend Runtime** | **Node.js (v22 LTS) + TypeScript + Fastify** | Low-overhead async I/O, native schema validation (`Zod`), fast SSE streaming, clean plugin architecture for Gateway & microservices. |
| **SQL & DB Access** | **`pg` (node-postgres) + Kysely + raw SQL migrations (`node-pg-migrate` / custom runner)** | **No heavy ORM (no Prisma/Mongoose)** hiding SQL—gives full control over `SET LOCAL`, CTEs, `pgvector` operators, `EXPLAIN ANALYZE`, advisory locks, and triggers. |
| **Database** | **PostgreSQL 17** (`pgvector`, `pgcrypto`, `pg_trgm`, `pg_stat_statements`) | Single engine handling relational integrity, RLS security, cryptographic hashing, full-text search, and HNSW vector similarity. |
| **Connection Pooling** | **PgBouncer** + `lru-cache` (Node) | Prevents connection exhaustion across dynamic tenant DBs and high-concurrency SSE workloads. |
| **Cache & Rate Limit** | **Redis 7** | Sub-millisecond tenant config/theme lookups, distributed sliding-window rate limits, and pub/sub cache invalidation. |
| **Message Broker** | **RabbitMQ** (or Redis Streams) | Reliable event delivery from the Outbox relay to Ingestion Workers with native Dead-Letter Exchanges (DLX) and acks. |
| **Object Storage** | **MinIO** (S3-compatible) | Stores raw uploaded company PDFs/assets cleanly outside Postgres using presigned upload/download URLs. |
| **AI & MCP Cluster** | **Separate Python 3.12 + FastAPI Server + `mcp` SDK (`FastMCP`)** + `PyMuPDF` / `tiktoken` + OpenAI / Gemini / Ollama | Dedicated AI microservice runtime for CPU-heavy PDF chunking, batch embeddings, SSE LLM orchestration, Hybrid RRF retrieval, and standards-compliant MCP Server/Client. |
| **Frontend** | **React 19 + Vite + TypeScript + Tailwind CSS + TanStack Query** | Fast Admin Studio SPA + lightweight embeddable Widget bundle with CSS variable theming and structured response renderers. |
| **Testing & Ops** | **Docker Compose + Vitest + Supertest** | One-command local multi-service environment (`*.localhost` subdomains), automated RLS isolation tests, hash-chain verification tests, and query benchmarks. |

---

## 7. Key End-to-End Flows (Concrete Summary)

1. **Tenant Onboarding & Dynamic Provisioning:**
   Admin signs up company *"Acme Corp"* → Control Plane creates `tenant` (`slug: acme`, `tier: shared_rls` or `dedicated_db`) + writes `TenantProvisionRequested` in `outbox_events` → Provisioning Worker either initializes RLS tenant config or runs `CREATE DATABASE db_t_<ulid> TEMPLATE tenant_template_db` with `statement_timeout` caps → caches `TenantRuntimeBundle` in Redis.
2. **Knowledge Upload & RAG Indexing:**
   Admin uploads `acme-handbook.pdf` → Control Plane issues MinIO presigned URL → confirms upload & emits `KnowledgeFileUploaded` via Outbox → RAG Worker downloads from MinIO, checks SHA-256 hash, chunks text with metadata, generates embeddings, inserts into `knowledge_chunks` inside an ACID transaction, and updates status to `indexed`.
3. **White-Label Chat + MCP + Hybrid RAG Execution:**
   End-user on `acme.com` opens embedded widget → Widget loads theme/fonts/formatting from `/v1/public/acme/config` (origin-verified) → sends question → Gateway checks rate limits & forwards to Chat Orchestrator → Orchestrator runs LLM + **MCP Client** → **MCP Server** invokes `search_company_knowledge` via `svc_tenant_ro` (RLS + HNSW + GIN RRF query) → LLM formats reply per `company://formatting-rules` → SSE streams answer + verified citations → Control/Audit logger appends hash-chained record.

---

## 8. Admin Roles & Tenant URL / Routing Contract

### A. Two-Tier Admin Separation
1. **Platform Super-Admin (ChameleonAI Operators):** Provisions/suspends tenants, assigns tenancy tiers (`shared_rls` vs. `dedicated_db`), enforces global quotas, and monitors database/worker health.
2. **Tenant Company Admin (e.g., Acme Corp's Admin):** Logs into the isolated Admin Studio for their organization to upload company files, configure concrete backend prompts, customize UI design/formatting, manage `allowed_origins`, configure external MCP webhook tools, and copy their generated chatbot URLs/embed code.

### B. Tenant URLs & Dynamic Routing (No Per-Tenant Server Sprawl)
When a tenant is published, the Admin Studio provides three distinct integration surfaces:
* **Hosted Frontend URL:** `https://<slug>.chat.chameleonai.dev` *(local dev: `http://<slug>.localhost`)* — standalone white-label React chat interface.
* **Embeddable Widget Snippet:** `<script src="https://cdn.chameleonai.dev/widget.js" data-bot-slug="<slug>" data-bot-key="pk_live_...">` — mounts on the tenant's own website/platform.
* **Tenant-Scoped Backend API URL:** `https://<slug>.api.chameleonai.dev/v1/chat` *(or `/v1/bots/<slug>/chat`)* — automatically used by the frontend/widget, or directly by the tenant's developers.

> **Key Architectural Rule:** ChameleonAI does **not** spin up separate Node.js backend processes per company. **One shared API Gateway & microservice cluster** dynamically resolves `<slug>` / subdomain / `public_widget_key` and routes requests to that tenant's cached config and isolated PostgreSQL data.

### C. What Is Saved in `platform_control_db` vs. Computed
To avoid brittle hardcoded environment URLs across `localhost`, staging, and production:
* **Stored in `platform_control_db` (`tenants` & `bot_configs`):**
  * `slug` (unique routing identifier, e.g., `acme`), `custom_domain` (optional CNAME, e.g., `help.acme.com`)
  * `public_widget_key` & hashed API keys (`api_keys` table)
  * `allowed_origins` (`TEXT[]` — strict CORS / anti-spoofing allowlist for where the frontend/widget is permitted to run)
  * Optional `regional_api_base` / `frontend_base` metadata (for multi-region routing or explicit endpoint display)
  * `tenant_mcp_tools` (optional URLs to the **tenant company's own backend APIs/webhooks**, e.g., `https://api.acme.com/orders`, encrypted with HMAC signing secrets so MCP tools can safely call Acme's backend)
* **Frontend → Backend Discovery Handshake:** The React frontend/widget extracts `<slug>`, calls `GET /v1/public/bots/<slug>/config` (verified against `Origin` + `public_widget_key`), and receives its theme, formatting schema, and active chat streaming endpoint dynamically.

---

## 9. Planned Documentation Series (`docs/`)

To keep specifications modular and actionable, the `docs/` folder follows a layer-by-layer sequence:
1. **`01-project-overview.md`** *(Done)* — Vision, problem/solution, concepts, layers, tech stack, and URL/routing contract.
2. **`02-admin-layer-specifications.md`** *(Done)* — Platform Super-Admin Console & Bot Studio internals: sales, overall, informational, statistical, security/audit UI & backing sources.
3. **`03-tenant-layer-specifications.md`** *(Done)* — Tenant Customer Portal: chatbots purchased, total money spent & billing, pending requests/approvals center, analytics, and security.
4. **`04-backend-layer-specifications.md`** *(Done)* — Node.js/TypeScript microservices (Gateway, Identity, Control Plane/Provisioner, Billing, Outbox/Audit) + PostgreSQL 17/PgBouncer/Redis/RabbitMQ/MinIO layer.
5. **`05-ai-layer-specifications.md`** *(Done)* — Separate Python/FastAPI AI Server cluster: RAG Ingestion Worker, AI Chat Orchestrator, ChameleonAI MCP Server, guardrails, and RAGAS evaluation.
6. **`06-packages-and-dependencies.md`** *(Done)* — Complete categorized package list (Frontend, Backend, DB, AI/RAG/MCP) with exact installation commands.
7. **`07-user-and-widget-layer-specifications.md`** *(Next)* — End-user Hosted Chat App & Embeddable Widget architecture, dynamic CSS theming, formatting renderer, origin handshake, and SSE streaming.
8. **`08-database-and-tenancy-specifications.md`** — Complete SQL schemas (`platform_control_db`, `shared_data_plane_db`, `tenant_template_db`), RLS policies, `pgcrypto` hash-chaining, Hybrid RRF queries, PgBouncer, and benchmarks.
9. **`09-implementation-roadmap.md`** — Phased build milestones and verification suite (RLS leak tests, chaos/DLQ tests, `EXPLAIN ANALYZE` benchmarks).
