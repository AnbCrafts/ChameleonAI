# ChameleonAI — Packages, Dependencies & Installation Guide

> **Document Purpose:** Complete, categorized inventory of every package and infrastructure image used across **Frontend**, **Backend**, **Database (DB)**, and **AI / RAG / MCP** layers—along with exact copy-paste installation commands matching the `D:\Anubhaw\Projects\ChameleonAI` directory layout (`frontend/`, `backend/`, `ai/`).

---

## 1. Frontend Layer (`frontend/`)

> **Already Installed (via `npm create vite@latest`):** `react` (`^19.3.1`), `react-dom` (`^19.3.1`), `vite`, `typescript`, `@vitejs/plugin-react`, `eslint`, `@types/react`, `@types/react-dom`, `@types/node`.

### Packages to Add
| Package | Category | Purpose in ChameleonAI |
| :--- | :--- | :--- |
| `react-router-dom` | Routing | Separates Super-Admin Console (`/super-admin/*`), Tenant Portal (`/tenant/*`), and Hosted Bot routes. |
| `@tanstack/react-query` | Server State | Caching, optimistic updates, cursor pagination, and smart polling for RAG/billing status. |
| `@tanstack/react-query-devtools` | DevTools | Inspecting query caches & invalidations during development. |
| `react-hook-form` + `@hookform/resolvers` + `zod` | Forms & Validation | Strict client-side validation for Prompt Studio, Design/Theme JSON, Allowed Origins, and MCP Tool schemas. |
| `tailwindcss` + `@tailwindcss/vite` | Styling | Utility-first styling for Admin Studio & Tenant Portal + CSS variable integration for white-label widget themes. |
| `lucide-react` + `clsx` + `tailwind-merge` | UI & Icons | Clean icon set and conditional class helpers for Shadcn-style UI components. |
| `recharts` | Charts & Stats | Sales/MRR waterfalls, per-bot spend attribution, traffic heatmaps, and RAG quality charts. |
| `react-markdown` + `remark-gfm` + `dompurify` | Chat Rendering | Safe rendering of `rich_markdown` bot responses, tables, and clickable inline citations without XSS. |

### Installation Commands (`frontend/`)
```powershell
cd D:\Anubhaw\Projects\ChameleonAI\frontend

# Production dependencies
npm install react-router-dom @tanstack/react-query react-hook-form @hookform/resolvers zod lucide-react clsx tailwind-merge recharts react-markdown remark-gfm dompurify

# Dev dependencies (Tailwind CSS v4 Vite plugin + Query DevTools + DOMPurify types)
npm install -D tailwindcss @tailwindcss/vite @tanstack/react-query-devtools @types/dompurify
```

---

## 2. Backend Microservices Layer (`backend/`)

> **Note:** Your `backend/package.json` is already initialized with `"type": "module"` and `"test": "vitest run"`. Database-specific Node packages are listed in **Section 3 (Database Layer)**—install both sets inside `backend/`.

### Packages to Install
| Package | Category | Purpose in ChameleonAI |
| :--- | :--- | :--- |
| `fastify` | Web / Gateway Framework | High-throughput HTTP server for API Gateway & Node microservices, native SSE proxy support. |
| `@fastify/cors` | Security / CORS | Enforces per-tenant `allowed_origins` anti-spoofing allowlists dynamically. |
| `@fastify/helmet` | Security Headers | Hardens HTTP security headers on Gateway & Admin APIs. |
| `@fastify/rate-limit` | Rate Limiting | Distributed Redis-backed sliding-window / token-bucket throttling per tenant & IP. |
| `@fastify/http-proxy` | Gateway Routing | Proxies API Gateway routes cleanly to internal Node services and the separate Python AI Server. |
| `@fastify/sensible` | HTTP Utilities | Standardized HTTP error helpers and assertions. |
| `zod` | Contracts & Validation | Runtime validation for API payloads, env vars, event schemas, and theme/formatting JSON. |
| `jose` | Auth (JWT / JWKS) | RS256/EdDSA JWT signing, rotation, and stateless `/.well-known/jwks.json` verification. |
| `argon2` | Password Hashing | Memory-hard password hashing (`Argon2id`) for Super-Admin & Tenant users. |
| `otplib` | MFA (2FA) | TOTP multi-factor authentication for `tenant_owner` and `platform_super_admin`. |
| `ulid` | Identifiers | Lexicographically sortable IDs (`bot_01jf...`, `db_t_01jf...`) ideal for B-Tree indexes & cursor pagination. |
| `lru-cache` | Dynamic Pooling | Bounded LRU cache of active `pg.Pool` connections for `dedicated_db` tenants. |
| `ioredis` | Cache & Pub/Sub | Caches `TenantRuntimeBundle`, rate-limit counters, and invalidation Pub/Sub channels. |
| `amqplib` | Message Broker | Publishes Outbox events & consumes billing/notification queues via RabbitMQ (with DLX/DLQ). |
| `@aws-sdk/client-s3` + `@aws-sdk/s3-request-presigner` | Object Storage | Generates presigned MinIO upload/download URLs for company knowledge files & avatars. |
| `pino` + `pino-pretty` | Observability | Fast structured JSON logging with `x-correlation-id` propagation. |
| `dotenv` | Configuration | Loads `.env` variables cleanly in local dev. |
| `typescript` + `tsx` + `vitest` + `supertest` | TS & Testing | TypeScript compilation, fast TS runner (`tsx watch`), and integration/RLS leak testing. |

### Installation Commands (`backend/`)
```powershell
cd D:\Anubhaw\Projects\ChameleonAI\backend

# Core backend & microservice dependencies
npm install fastify @fastify/cors @fastify/helmet @fastify/rate-limit @fastify/http-proxy @fastify/sensible zod jose argon2 otplib ulid lru-cache ioredis amqplib @aws-sdk/client-s3 @aws-sdk/s3-request-presigner pino dotenv

# Dev, TypeScript & testing dependencies
npm install -D typescript tsx @types/node @types/amqplib pino-pretty vitest supertest @types/supertest
```

---

## 3. Database & Infrastructure Layer (`DB`)

Covers **Node.js DB tooling** (`backend/`), **Python DB drivers** (`ai/`), **PostgreSQL extensions**, and **Docker containers**.

### A. Node.js PostgreSQL Packages (`backend/`)
| Package | Purpose in ChameleonAI |
| :--- | :--- |
| `pg` + `@types/pg` | Core PostgreSQL driver giving raw control over transactions (`BEGIN; SET LOCAL app.tenant_id = ...; COMMIT;`) and `EXPLAIN ANALYZE`. |
| `kysely` | Type-safe SQL query builder for complex CTEs, joins, and keyset pagination without ORM abstraction leaks. |
| `pg-format` | Safe SQL identifier escaping (`%I`) for dynamic `CREATE DATABASE db_t_<ulid>` provisioning (prevents DDL SQL injection). |
| `node-pg-migrate` | Forward/backward raw SQL migration runner for Control Plane and Data Plane schemas. |

```powershell
cd D:\Anubhaw\Projects\ChameleonAI\backend

npm install pg kysely pg-format node-pg-migrate
npm install -D @types/pg
```

### B. Python PostgreSQL Packages (`ai/`)
*(Installed inside the `ai/.venv` virtual environment in Section 4)*
| Package | Purpose in ChameleonAI |
| :--- | :--- |
| `psycopg[binary,pool]` | Modern async PostgreSQL v3 driver used by the AI Orchestrator, MCP Server (`svc_tenant_ro`), and Ingestion Worker (`svc_tenant_rw`). |
| `pgvector` | Registers PostgreSQL `vector` types natively with `psycopg` for fast HNSW cosine queries & batch inserts. |

### C. Required PostgreSQL Extensions (Enabled via SQL)
Run inside `shared_data_plane_db` and `tenant_template_db` during DB initialization:
```sql
CREATE EXTENSION IF NOT EXISTS vector;              -- pgvector (HNSW embeddings)
CREATE EXTENSION IF NOT EXISTS pgcrypto;            -- SHA-256 hash-chained audit logs & field encryption
CREATE EXTENSION IF NOT EXISTS pg_trgm;             -- Trigram fuzzy matching for typos/product codes
CREATE EXTENSION IF NOT EXISTS btree_gist;          -- Exclusion / temporal range constraints
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;  -- Slow-query telemetry for Super-Admin console
```

### D. Docker Infrastructure Images (Root `docker-compose.yml`)
| Image | Role |
| :--- | :--- |
| `pgvector/pgvector:pg17` | PostgreSQL 17 server with `pgvector` pre-installed. |
| `edoburu/pgbouncer:latest` | Lightweight PgBouncer supporting wildcard (`*`) transaction pooling for dynamic DBs. |
| `redis:7-alpine` | Runtime bundle cache, sliding-window rate limiter, and Pub/Sub notifications. |
| `rabbitmq:3-management-alpine` | Event broker + Dead-Letter Queues (with web UI on port `15672`). |
| `minio/minio:latest` | Local S3-compatible object storage for uploaded company PDFs & assets. |

```powershell
# Optional: pre-pull infrastructure images ahead of docker compose up
docker pull pgvector/pgvector:pg17
docker pull edoburu/pgbouncer:latest
docker pull redis:7-alpine
docker pull rabbitmq:3-management-alpine
docker pull minio/minio:latest
```

---

## 4. AI, RAG & MCP Layer (`ai/` — Separate Python Server Cluster)

Runs inside `D:\Anubhaw\Projects\ChameleonAI\ai` using an isolated Python virtual environment (`.venv`).

### Core AI Packages
| Package | Category | Purpose in ChameleonAI |
| :--- | :--- | :--- |
| `fastapi` + `uvicorn[standard]` | AI Server Runtime | Async HTTP/SSE server for the AI Chat Orchestrator & health endpoints. |
| `pydantic` + `pydantic-settings` | Validation & Config | Validates `structured_cards` LLM JSON outputs and typed environment settings. |
| `mcp` | Model Context Protocol | Official Python MCP SDK (`FastMCP`) powering `mcp-server` (Streamable HTTP) & Orchestrator's MCP Client. |
| `openai` + `google-genai` + `anthropic` | LLM & Embeddings | Provider-abstracted adapters for chat completions and text embeddings. |
| `httpx` | Async HTTP Client | Streaming calls to Ollama/external APIs and SSRF-guarded tenant MCP webhook execution. |
| `tenacity` | Resilience | Exponential backoff + jitter retries for LLM API rate limits (`429`) and transient errors. |
| `pymupdf` | PDF Parser | High-speed text, layout, and page-number extraction (`fitz`) from company PDFs. |
| `python-docx` + `beautifulsoup4` + `trafilatura` | Doc & Web Parsing | Extracts clean text/tables from `.docx` files and crawled company help-center URLs. |
| `tiktoken` | Tokenization | Exact token counting for 400–600 token chunking, prompt budgets, and billing usage logs. |
| `psycopg[binary,pool]` + `pgvector` | Vector DB Client | Executes Hybrid RRF SQL (`HNSW` + `tsvector` + `pg_trgm`) and transactional chunk ingestion. |
| `aio-pika` + `redis` + `boto3` | Infra Clients | Async RabbitMQ consumer (`ai-ingestion-worker`), Redis cache/PubSub, and MinIO S3 downloads. |
| `structlog` + `python-dotenv` | Logging & Env | Correlation-ID structured JSON logging across AI worker & orchestrator turns. |
| `pytest` + `pytest-asyncio` | Testing | Unit, prompt-injection, SSRF-guard, and MCP tool integration tests. |

### Optional Heavy AI Extensions *(Install only when enabling local models / OCR / RAGAS evals)*
| Package | Purpose |
| :--- | :--- |
| `ragas` | Automated offline Faithfulness, Context Precision & Answer Relevance benchmarking. |
| `sentence-transformers` | Local Cross-Encoder reranking (`bge-reranker`) or local embeddings without external API calls. |
| `pytesseract` | OCR text extraction fallback for scanned image-only PDFs (requires Tesseract binary on OS). |
| `presidio-analyzer` | Enterprise-grade NER PII detection & redaction before logging/LLM calls. |

### Installation Commands (`ai/`)
```powershell
cd D:\Anubhaw\Projects\ChameleonAI\ai

# 1. Create & activate virtual environment
python -m venv .venv
.\.venv\Scripts\Activate.ps1

# 2. Upgrade pip & install core AI + RAG + MCP + DB packages
python -m pip install --upgrade pip
pip install fastapi "uvicorn[standard]" pydantic pydantic-settings mcp openai google-genai anthropic httpx tenacity pymupdf python-docx beautifulsoup4 trafilatura tiktoken "psycopg[binary,pool]" pgvector aio-pika redis boto3 structlog python-dotenv pytest pytest-asyncio

# 3. (Optional) Install RAG evaluation & local reranker/OCR/PII tools
# pip install ragas sentence-transformers pytesseract presidio-analyzer

# 4. Freeze dependencies for reproducible Docker builds
pip freeze > requirements.txt
```

*(Note: If PowerShell blocks `Activate.ps1` due to ExecutionPolicy, run `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned` or invoke `.\.venv\Scripts\python.exe -m pip install ...` directly.)*

---

## 5. Quick Verification Checklist

After running the commands above:
1. **`frontend/`:** `npm run dev` starts Vite cleanly on `http://localhost:5173`.
2. **`backend/`:** `npx tsc --version` and `npx vitest --version` resolve cleanly.
3. **`ai/`:** `.\.venv\Scripts\python.exe -c "import fastapi, mcp, fitz, psycopg, pgvector; print('AI stack ready')"` prints `AI stack ready`.
4. **Docker:** `docker --version` and `docker compose version` confirm container runtime readiness.
