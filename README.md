# quoteCollector

A full-stack social quote-archiving Progressive Web App (PWA) and end-to-end PostgreSQL Medallion data warehouse built on **React, Vite, Tailwind CSS, and Supabase**.

Designed for rapid mobile quote capture on the spot and rich desktop consumption, editing, and group leaderboards.

---

## Architecture Overview

`quoteCollector` separates **operational transactional workloads (OLTP)** from **analytical reporting & leaderboard workloads (OLAP)** using a three-tier **Medallion Architecture** inside PostgreSQL:

* **Bronze Layer (`public` schema):** Normalized 3NF operational tables handling real-time CRUD operations, Row Level Security (RLS), soft deletes, and B-tree foreign-key indexing.
* **Silver Layer (`silver` schema):** Decoupled SQL views standardizing column conventions, resolving "ghost user" states, computing text metrics (`word_count`, `character_count`), and filtering invalid rating scores.
* **Gold Layer (`gold` schema):** Pre-joined, human-readable Materialized Views (`obt_quotes` and `agg_group_leaderboards`) backed by unique indexes for zero-downtime `CONCURRENTLY` refreshes via `pg_cron` and guarded by a `SECURITY DEFINER` RPC boundary.

---

## Entity-Relationship Diagram (Bronze Layer)

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : "optional login link (user_id)"
    PROFILES ||--o{ GROUP_MEMBERS : "belongs to"
    GROUPS ||--o{ GROUP_MEMBERS : "contains"
    GROUPS ||--o{ QUOTES : "scoped to"
    PROFILES ||--o{ QUOTES : "authors (author_id)"
    PROFILES ||--o{ QUOTES : "records (recorder_id)"
    QUOTES ||--o{ RATINGS : "receives"
    PROFILES ||--o{ RATINGS : "submits"

    PROFILES {
        uuid id PK
        uuid user_id FK "Nullable (supports ghost profiles)"
        varchar first_name
        varchar last_name
        varchar username UK
        timestamptz created_at
    }

    GROUPS {
        uuid id PK
        varchar name
        varchar description
        timestamptz created_at
    }

    GROUP_MEMBERS {
        uuid group_id PK, FK
        uuid profile_id PK, FK
        uuid id "Surrogate ID"
        varchar role "admin | member"
        timestamptz created_at
    }

    QUOTES {
        uuid id PK
        uuid group_id FK
        uuid author_id FK
        uuid recorder_id FK
        varchar quote
        boolean is_anon
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_on "Soft delete timestamp"
    }

    RATINGS {
        uuid quote_id PK, FK
        uuid profile_id PK, FK
        numeric rating "CHECK (1 to 5)"
        timestamptz created_at
        timestamptz updated_at
    }
```

---

## Key Data Engineering & Security Decisions

### 1. Ghost-User Decoupling
Friends can be quoted in a group before creating an account. `profiles.id` acts as the universal internal entity key across `group_members`, `quotes`, and `ratings`, while `profiles.user_id` (nullable FK to `auth.users`) links an active login once claimed.

### 2. Composite Keys & Full Index Coverage
* **`group_members (group_id, profile_id)`** and **`ratings (quote_id, profile_id)`** enforce relational uniqueness at the database level and power atomic `UPSERT` operations.
* Dedicated B-tree indexes cover every foreign key and trailing composite key column (`idx_group_members_profile_id`, `idx_quotes_group_id`, `idx_quotes_author_id`, `idx_quotes_recorder_id`, `idx_ratings_profile_id`) to eliminate sequential scans.

### 3. Fan-Out Prevention & Window Functions in Gold
* `gold.agg_group_leaderboards` isolates `authored_stats` and `recorded_stats` into separate Common Table Expressions (CTEs) before joining onto `silver.bridge_group_members`, preventing Cartesian row multiplication.
* Computes group-partitioned rankings via `DENSE_RANK()` across both authored and recorded quotes while excluding `is_anon = true` submissions from public recorder counts.

### 4. Zero-Downtime Materialized View Refreshes (`pg_cron`)
* Unique indexes (`idx_gold_obt_quotes_id` and `idx_gold_agg_group_leaderboards_pk`) allow `REFRESH MATERIALIZED VIEW CONCURRENTLY` to diff and update rows in the background without blocking concurrent readers.
* Automated on a **daily schedule** (`agg_group_leaderboards`) and **weekly schedule** (`obt_quotes`).

### 5. Defense-in-Depth Security (RLS + RPC Guard)
* All `public` tables enforce strict Row Level Security scoped exclusively to `authenticated` group members via a `SECURITY DEFINER` helper (`public.get_my_profile_id()`) that avoids RLS recursion.
* Direct API access to the `silver` and `gold` schemas is revoked (`REVOKE ALL`). Frontend leaderboard queries pass through `public.get_group_leaderboard(target_group_id)`, which validates active group membership before returning Gold rows.
* Anonymous quotes mask both `recorder` (`'Anonymous'`) and `recorder_id` (`NULL`) in Gold views.

---

## Repository Structure

```text
quoteCollector/
├── database/
│   ├── 01_bronze_schema.sql       # Normalized tables, composite keys, and B-tree indexes
│   ├── 02_rls_policies.sql        # Helper functions, table RLS policies, schema revokes, and leaderboard RPC
│   ├── 03_silver_views.sql        # Dimensional, fact, and bridge transformation views
│   └── 04_gold_mviews.sql         # Materialized views, unique indexes, and pg_cron schedules
├── src/
│   ├── components/                # Reusable Tailwind UI components & route guards
│   ├── context/                   # AuthContext (persistent session hydration)
│   ├── lib/                       # Supabase client configuration
│   ├── pages/                     # Mobile capture & desktop feed/leaderboard views
│   └── services/                  # Modular Supabase data-access layer
├── .env.local                     # Local environment variables (gitignored)
└── vercel.json                    # SPA routing configuration
```

---

## Database Setup Order

To provision the database from scratch on a fresh Supabase / PostgreSQL instance (with `pg_cron` enabled), execute the scripts in `database/` in the following order:

1. **`database/01_bronze_schema.sql`** — Creates core tables, constraints, and indexes.
2. **`database/03_silver_views.sql`** — Creates the `silver` schema and transformation views.
3. **`database/04_gold_mviews.sql`** — Creates the `gold` schema, materialized views, unique indexes, and `pg_cron` jobs.
4. **`database/02_rls_policies.sql`** — Enables RLS on all `public` tables, applies access policies, locks down `silver`/`gold` schemas, and creates `public.get_group_leaderboard()` (depends on `gold.agg_group_leaderboards` existing first).

---

## Local Frontend Development

1. **Install dependencies:**
    ```bash
    npm install
    ```
2. **Configure environment variables:**
    Create a `.env` file in the root directory:
    ```env
    VITE_SUPABASE_URL=your_supabase_project_url
    VITE_SUPABASE_ANON_KEY=your_supabase_anon_key
    ```
3. **Run the development server:**
    ```bash
    npm run dev
    ```
