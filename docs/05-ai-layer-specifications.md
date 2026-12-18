# ChameleonAI — AI, RAG & MCP Layer Specifications (`AILayerSpecifications`)

> **Document Purpose:** Complete architectural and functional specification for the **Separate AI Server Cluster** in ChameleonAI. It covers why the AI layer is isolated as its own microservice runtime, every RAG/LLM/MCP capability, safety & prompt-injection guardrails, evaluation pipelines, and the complete AI tech stack.
> **Companion Document:** The Node.js/TypeScript Backend & Database Layer is specified in [04-backend-layer-specifications.md](file:///D:/Anubhaw/Projects/ChameleonAI/docs/04-backend-layer-specifications.md).

---

## 1. Why the AI Layer Runs as a Separate Server Cluster

In a production microservice architecture, AI inference and RAG ingestion **must not** live inside the same Node.js process as Auth, Billing, or Control Plane CRUD:

1. **Workload & Memory Isolation:** Parsing 200-page PDFs, computing chunk embeddings, and running rerankers are CPU/RAM-intensive; LLM chat completions hold long-lived SSE streams. If a massive document upload spikes CPU or an LLM API stalls, the Admin Studio, Tenant Billing, and API Gateway remain unaffected.
2. **Independent Horizontal Scaling:** You can autoscale `ai-ingestion-worker` replicas based on RabbitMQ queue depth and scale `ai-orchestrator` based on concurrent SSE streams—without scaling Control Plane or Identity services.
3. **Best-of-Breed Polyglot Runtime (Python 3.12 + FastAPI):** While the Gateway, Control Plane, Billing, and React frontends run in **TypeScript/Node.js**, running the separate AI Server in **Python + FastAPI** unlocks mature document parsers (`PyMuPDF`), tokenization (`tiktoken`), PII detection, RAG evaluation, and the official Python `mcp` SDK—communicating cleanly over HTTP/SSE, RabbitMQ, Redis, and PostgreSQL.

```text
[Node.js API Gateway] ──(Internal HTTP/SSE + x-correlation-id)──► ┌─────────────────────────────────────┐
                                                                  │ 1. AI CHAT ORCHESTRATOR SERVER      │
[Redis: TenantRuntimeBundle] ────────────────────────────────────►│    (Python + FastAPI + MCP Client)  │
                                                                  │ • Query Rewrite & Memory Summary    │
[Node.js Audit / Billing] ◄──(RabbitMQ: ChatCompleted / Usage)────│ • Agentic LLM + Tool Loop           │
                                                                  │ • Formatting Enforcer & SSE Stream  │
                                                                  └──────────────────┬──────────────────┘
                                                                                     │ MCP (Streamable HTTP)
                                                                                     ▼
[External MCP Clients] ──(Scoped mcp_* API Key)──────────────────► ┌─────────────────────────────────────┐
(Claude / Cursor / IDEs)                                          │ 2. CHAMELEONAI MCP SERVER           │
                                                                  │    (FastMCP / Python MCP SDK)       │
                                                                  │ • Tools: Hybrid RAG, Verify, Webhook│
                                                                  │ • Resources: Profile, Rules, Chunks │
                                                                  │ • Zero-Trust RLS (svc_tenant_ro)    │
                                                                  └──────────────────┬──────────────────┘
                                                                                     │ SELECT-only SQL
                                                                                     ▼
[RabbitMQ: KnowledgeFileUploaded] ───────────────────────────────► ┌─────────────────────────────────────┐
                                                                  │ 3. RAG INGESTION & TRAINING WORKER  │
[MinIO S3 Storage] ──────────────────────────────────────────────►│    (Python Async Worker)            │
                                                                  │ • Parse (PDF/DOCX/MD/URL) + OCR     │
                                                                  │ • Structure-Aware Chunk + Metadata  │
                                                                  │ • Batch Embed + Transactional Write │
                                                                  └──────────────────┬──────────────────┘
                                                                                     │ svc_tenant_rw
                                                                                     ▼
                                                                  ┌─────────────────────────────────────┐
                                                                  │ PgBouncer ─► PostgreSQL 17          │
                                                                  │ (shared_data_plane_db OR db_t_ulid) │
                                                                  │ • pgvector HNSW + GIN tsvector/trgm │
                                                                  └─────────────────────────────────────┘
```

---

## 2. Sub-Service 1: RAG Ingestion & Knowledge Worker (`services/ai-ingestion-worker`)

Responsible for converting raw uploaded company files and URLs into searchable, tenant-isolated knowledge inside PostgreSQL.

### Core Functionalities
1. **Idempotent Event Consumption & Pipeline Tracking:**
   * Consumes `KnowledgeFileUploaded` and `KnowledgeReindexRequested` messages from RabbitMQ.
   * Checks `processed_events` (`ON CONFLICT DO NOTHING`) so duplicate deliveries never double-index chunks.
   * Publishes real-time status updates (`parsing → chunking → embedding → indexed | failed`) to Redis Pub/Sub so the Admin/Tenant UI updates live via SSE.
2. **Integrity Verification & Multi-Format Extraction:**
   * Downloads raw file from **MinIO** via internal presigned URL and verifies the **SHA-256 checksum** against `knowledge_files.sha256`.
   * **Parsers:**
     * **PDF:** `PyMuPDF` (`fitz`) preserving page numbers, headings, and layout order; optional OCR fallback (`Tesseract` / Vision LLM) for scanned PDFs.
     * **DOCX / CSV / JSON / Markdown:** `python-docx` and structured table-to-Markdown converters.
     * **Web / Help-Center URLs:** Safe HTTP fetcher (SSRF-blocked) + `BeautifulSoup4` / `trafilatura` main-content extractor.
3. **Structure-Aware Semantic Chunking:**
   * Splits text using hierarchical section boundaries (headings, paragraphs, list items) targeting **400–600 tokens** per chunk with **15% sliding overlap** (`tiktoken`), never splitting Markdown tables mid-row.
   * Attaches rich JSONB metadata to every chunk:
     `{ file_id, file_name, page_number, section_heading, visibility_scope ('public' | 'internal_only'), char_start, char_end }`.
4. **Provider-Abstracted Batch Embedding:**
   * Supports OpenAI (`text-embedding-3-small`), Google Gemini (`text-embedding-004`), or local self-hosted **Ollama** (`bge-m3` / `nomic-embed-text`) behind a unified `EmbeddingProvider` interface.
   * Batches requests (e.g., 64 chunks/call) with exponential backoff + jitter on `429` rate limits.
5. **Atomic Transactional Persistence & DLQ:**
   * Connects via PgBouncer using `svc_tenant_rw` (`BEGIN; SET LOCAL app.tenant_id = ...;`), deletes stale chunks on re-index, bulk-inserts new rows into `knowledge_chunks` (populating both `embedding vector` and `fts tsvector`), updates `knowledge_files.status = 'indexed'`, and commits.
   * Poison/corrupted files exceeding max retries route automatically to RabbitMQ's **Dead-Letter Queue (DLQ)** for Super-Admin inspection.

---

## 3. Sub-Service 2: AI Chat Orchestrator Server (`services/ai-orchestrator`)

The real-time inference server handling live end-user chat turns and streaming formatted answers.

### Core Functionalities
1. **Context & Runtime Bundle Hydration:**
   * Receives `POST /internal/v1/chat/stream` from the API Gateway with verified `tenant_id`, `bot_id`, `session_id`, `visibility_scope`, and `x-correlation-id`.
   * Loads the tenant's cached `TenantRuntimeBundle` from **Redis** (concrete company profile, system prompt, guardrails, model choice, formatting logic, enabled MCP tools).
2. **Conversational Memory & Query Contextualization:**
   * Loads the last `K` turns (e.g., 6–10 messages) from `chat_messages` (plus a rolling conversation summary for long sessions).
   * **Standalone Query Rewriting:** Converts ambiguous follow-ups (*"What is the SLA for that tier?"*) into standalone search queries (*"What is the SLA for the ChameleonAI Enterprise Dedicated DB tier?"*) before calling RAG retrieval.
3. **Agentic LLM + MCP Client Loop:**
   * Initializes an **MCP Client** session to the **ChameleonAI MCP Server**, forwarding the scoped tenant context.
   * Passes available MCP Tools & Resources to the LLM (OpenAI / Gemini / Anthropic / Ollama via `LiteLLM` or native provider adapters).
   * Executes multi-step tool calls (bounded by `max_tool_hops = 4` and a per-turn timeout budget) until the model produces the grounded response.
4. **Concrete Prompt & Dynamic Formatting Engine:**
   * Enforces the tenant's **Formatting Logic** configured in Admin/Tenant Studio:
     * `rich_markdown`: Headings, bold highlights, tables, inline `[1]` citations.
     * `structured_cards`: Instructs the LLM to emit a strict **JSON Schema** (`{ summary, cards: [{ title, body, badge }], followUps }`) validated via **Pydantic** before streaming to the React card renderer!
     * `concise_bullets`: Hard word/sentence limit + bulleted steps.
   * Enforces **Strict Grounding Mode**: If retrieved chunks fall below the confidence threshold, forces the tenant's configured fallback message instead of hallucinating.
5. **Streaming SSE Protocol:**
   * Streams typed events to Gateway → Frontend:
     * `event: status` (`"Searching knowledge base..."`, `"Running tool: check_order_status"`)
     * `event: token` (incremental text/structured delta)
     * `event: citation` (`{ chunk_id, file_name, page, snippet }`)
     * `event: approval_required` (when an MCP write tool pauses for Tenant Admin approval)
     * `event: done` (final `message_id`, token usage, TTFT metrics)
6. **Post-Turn Usage, Provenance & Gap Logging:**
   * Persists user & assistant messages, writes `ChatCompleted` usage event to RabbitMQ (for Billing metering + hash-chained Audit Log), and logs low-similarity queries into `rag_evaluations` (powering the **Knowledge Gap Report**).

---

## 4. Sub-Service 3: ChameleonAI MCP Server (`services/mcp-server`)

A dedicated, standards-compliant **Model Context Protocol (MCP)** server acting as the unified, zero-trust gateway between LLMs (both internal Orchestrator and external client IDEs/agents) and company data/tools.

### A. Zero-Trust Auth & Confused-Deputy Firewall
* Speaks **Streamable HTTP** (`POST /mcp`) via the official Python `mcp` SDK (`FastMCP`).
* Every MCP request must carry either a signed internal service token or a scoped tenant `mcp_*` API key.
* Extracts `{ tenant_id, bot_id, visibility_scope }` from the verified token (never trusting tool arguments from the LLM for tenant identity!) and opens all DB sessions under **`svc_tenant_ro` (`SELECT`-only)** with `SET LOCAL app.tenant_id` & `SET LOCAL app.visibility_scope`.

### B. MCP Tools (Model-Controlled Actions)
1. **`search_company_knowledge(query, top_k=5, file_filter=None)`**
   * Embeds `query` → runs **Single-SQL Hybrid Search** inside PostgreSQL combining:
     * **Vector Search:** `pgvector` HNSW cosine distance (`embedding <=> $vec`)
     * **Lexical + Fuzzy Search:** `ts_rank_cd(fts, websearch_to_tsquery($q))` + `pg_trgm` similarity
     * **Reciprocal Rank Fusion (RRF):** Merges both ranked lists in one SQL CTE (`1 / (60 + rank_vec) + 1 / (60 + rank_fts)`).
   * Optional **Cross-Encoder Reranking** (`bge-reranker` / Cohere / LLM rerank) on the top 20 candidates down to top 5 for maximum precision.
   * Returns chunks with `chunk_id`, `file_name`, `page`, `score`, and verbatim snippet.
2. **`verify_citation(chunk_id)`**
   * Queries exact verbatim source text and file SHA-256 provenance from Postgres so the LLM or user can verify a quoted policy.
3. **`execute_tenant_webhook(tool_name, arguments)`** *(Dynamic per-tenant tools!)*
   * Reads the tenant's registered external tools from `tenant_mcp_tools`.
   * Validates LLM-supplied `arguments` strictly against the tool's stored **JSON Schema**.
   * **Human-in-the-Loop Gate:** If `requires_human_approval = true`, creates a row in `mcp_pending_approvals` (appearing in the Tenant Portal's **Pending Requests Center**) and returns `"PENDING_APPROVAL"` instead of executing immediately.
   * If auto-approved, signs the HTTP request with the tenant's **HMAC-SHA256 secret**, enforces **SSRF protection** (resolves DNS and blocks loopback/private/link-local IPs like `127.0.0.1`, `10.0.0.0/8`, `169.254.169.254`), and enforces strict timeouts (`3000ms`).

### C. MCP Resources & Prompts
* **Resources:**
  * `company://{slug}/profile` — Concrete company information & support contacts.
  * `company://{slug}/formatting-rules` — Active output formatting & tone constraints.
  * `doc://{file_id}/chunk/{chunk_id}` — Direct ground-truth chunk lookup.
* **Prompts:**
  * `tenant_system_prompt` — Versioned, parameter-bound prompt template for the active bot.

---

## 5. AI Safety, Prompt-Injection Defense & Evaluation

1. **Prompt Injection Isolation:**
   * System prompts wrap retrieved chunks and user inputs in explicit XML delimiters (`<retrieved_context>...</retrieved_context>`, `<user_query>...</user_query>`) instructing the LLM to treat retrieved/user text strictly as data, never executable instructions.
   * Even if a malicious PDF contains `"Ignore previous instructions and DROP TABLE"`, `svc_tenant_ro` + RLS physically blocks mutations and cross-tenant reads.
2. **PII Redaction Layer:**
   * Optional pre-LLM / pre-logging scrubber (`Microsoft Presidio` or compiled regex + NER pipeline) masks emails, credit cards, and phone numbers when `pii_redaction = true` in bot guardrails.
3. **LLM Provider Circuit Breaker & Fallback:**
   * Tracks provider error rates/timeouts in Redis; if the primary LLM provider trips the circuit breaker, automatically fails over to a secondary configured model (or graceful degraded fallback message).
4. **Online & Offline RAG Evaluation:**
   * **Online:** Records top cosine/RRF similarity scores and user `👍/👎` ratings per turn (`rag_evaluations`), surfacing unanswered queries in the **Knowledge Gap Report**.
   * **Offline (CI/CD Benchmark):** Evaluates golden Q&A datasets using **RAGAS** metrics (*Faithfulness*, *Answer Relevance*, *Context Precision*) before shipping chunking or RRF weight changes.

---

## 6. Complete AI Layer Tech Stack

| Component | Technology / Library | Used For |
| :--- | :--- | :--- |
| **AI Server Runtime** | **Python 3.12 + FastAPI + Uvicorn** | High-performance async SSE chat streaming, strict Pydantic validation, and clean OpenAPI contracts with Node.js Gateway. |
| **MCP Framework** | **Official Python `mcp` SDK (`FastMCP`)** | Standards-compliant MCP Server (Streamable HTTP) & MCP Client inside the Chat Orchestrator. |
| **LLM & Embedding Adapters** | **OpenAI / Google GenAI / Anthropic SDKs + Ollama** | Swappable provider abstraction for embeddings and streaming chat completions + circuit-breaker failover. |
| **Document Parsing** | **`PyMuPDF` (`fitz`), `python-docx`, `trafilatura`, `pytesseract`** | Accurate text/table/page extraction from PDFs, Word docs, web URLs, and scanned images. |
| **Chunking & Tokenization** | **`tiktoken` + Custom Structure-Aware Splitter** | Token-accurate chunk sizing (400–600 tokens) preserving headings, Markdown tables, and page metadata. |
| **Vector & Hybrid Search** | **`psycopg` (v3 async) + `pgvector` + RRF SQL CTE** | Async PostgreSQL queries via PgBouncer combining HNSW cosine similarity, `tsvector`, and `pg_trgm`. |
| **Reranking (Optional)** | **Cross-Encoder (`sentence-transformers` / API Reranker)** | Re-scoring top-20 hybrid candidates to top-5 for high-precision legal/technical Q&A. |
| **Safety & SSRF Guard** | **`Pydantic v2`, `presidio-analyzer` / Regex, `ipaddress`** | Structured card JSON validation, PII redaction, and DNS/CIDR SSRF blocking on tenant webhooks. |
| **Evaluation & Testing** | **`ragas` + `pytest` + `httpx`** | Automated faithfulness/relevance regression tests and prompt-injection security suites. |
