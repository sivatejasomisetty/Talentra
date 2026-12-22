# Talentra Demo Benchmark Baseline (`talentra-dev-ksai`)

> **Important scope disclaimer:** All measurements below were captured on the small **demo dataset** (`seed/demo_seed.sql` — 1 candidate profile, 1 job requirement, 1 application, 1 gig request, 1 wallet ledger entry). These numbers verify query-plan correctness and index eligibility on PostgreSQL 18.7; they do **not** validate full-scale (1M candidates / 100K jobs / 5M applications) or laptop-scale performance.

> **Historical snapshot:** This report records a run from 2026-12-18 against migrations V001-V018. It is not evidence that V019 or any later migration is present on the current shared branch, and it does not replace the required branch-ledger check or a fresh run after schema changes.

## Environment

- **Neon Project:** `Talentra` (`super-lab-40737991`, org `Siva Tech`)
- **Branch:** `talentra-dev-ksai` (`br-young-mouse-bizhtkwh`)
- **Database:** `talentradb`
- **PostgreSQL:** `PostgreSQL 18.7 (fc890652) on aarch64-unknown-linux-gnu`
- **Region:** `aws-ap-southeast-1`
- **Schema Baseline:** `V001`–`V018` applied cleanly
- **Execution Date:** 2026-12-18 UTC

## Demo Row Counts (`benchmarks/row_counts.sql`)

| Table | Row Count |
| --- | ---: |
| `billing.wallet_ledger_entry` | 1 |
| `gig.gig_assignment` | 0 |
| `gig.gig_request` | 1 |
| `identity.user_account` | 8 |
| `profile.candidate_access_grant` | 2 |
| `profile.candidate_profile` | 1 |
| `recruitment.application` | 1 |
| `recruitment.application_status_event` | 1 |
| `recruitment.job_requirement` | 1 |

## `EXPLAIN (ANALYZE, BUFFERS)` Summary (Q01–Q12 from `benchmarks/benchmark_queries.sql`)

| Query | Description | Primary Access Path Observed | Planning (ms) | Execution (ms) | Buffers (`shared hit`) | Notes |
| --- | --- | --- | ---: | ---: | ---: | --- |
| **Q01** | Published job search by location/category | `Seq Scan on job_requirement` | 0.118 | 0.035 | 1 | 1-row table; planner prefers 1-page `Seq Scan` over `idx_job_requirement_public_search` at demo size. |
| **Q02** | Candidate full-text search | `Bitmap Index Scan on idx_candidate_profile_name` (GIN) | 0.096 | 0.029 | 4 | GIN full-text index already selected by planner. |
| **Q03** | Candidate application history | `Bitmap Index Scan on idx_application_candidate_time` + `Hash Join` (`job_requirement`) | 0.180 | 0.092 | 4 | Index on `(candidate_profile_id, submitted_at DESC)` used. |
| **Q04** | Employer pipeline counts by status | `Bitmap Index Scan on idx_application_job_status_time` + `GroupAggregate` | 0.081 | 0.046 | 3 | Index on `(job_requirement_id, application_status_key, submitted_at DESC)` used. |
| **Q05** | Recruiter assigned jobs + app counts (benchmark UUID) | `Index Only Scan on uq_job_team_member_active` | 0.190 | 0.040 | 1 | 0 rows returned for `10000000-...-0002` (benchmark UUID); `Heap Fetches: 0`. |
| **Q05 (demo)** | Recruiter assigned jobs + app counts (demo recruiter `...0005`) | `Index Only Scan on uq_job_team_member_active` -> `Index Scan` on `job_requirement` & `application` | 0.225 | 0.093 | 6 | 1 row returned; all 3 join steps used indexes (`idx_application_job_status_time`). |
| **Q06** | University placement visibility count | `Bitmap Index Scan on uq_application_visibility_grant_active` -> `Index Scan on application_pkey` | 0.118 | 0.044 | 4 | Partial active-grant index used. |
| **Q07** | Consultant accepted engagements & submissions | `Hash Right Join` (`Seq Scan` on `consultant_engagement` & `sourced_candidate`) | 0.119 | 0.056 | 1 | Small-table `Seq Scan` (1 / 0 rows). |
| **Q08** | Open gig requests with remaining capacity | `Index Scan using idx_gig_request_public_open` | 0.055 | 0.031 | 3 | Partial index `(start_at) WHERE request_status_key='gig_request_status.open'` used. |
| **Q09** | Latest wallet ledger entries | `Index Scan using idx_wallet_ledger_time` | 0.059 | 0.028 | 4 | Index `(wallet_id, created_at DESC)` used. |
| **Q10** | Outbox worker polling query | `Index Scan using idx_outbox_poll` | 0.213 | 0.022 | 3 | Partial index `(outbox_status_key, available_at, id)` used (0 rows). |
| **Q11** | Duplicate-name data-quality aggregation | `Seq Scan on candidate_profile` + `HashAggregate` | 0.091 | 0.030 | 1 | Expected full scan across candidate names; at scale consider functional index on `lower(full_name)` if run frequently. |
| **Q12** | Recent 30-day profile access summary | `Seq Scan on profile_access_event` + `HashAggregate` | 0.122 | 0.021 | 10 | 0 rows in demo; at scale monitor `(occurred_at)` index vs `idx_profile_access_tenant_type_time`. |

## Sample Full `EXPLAIN (ANALYZE, BUFFERS)` Outputs

### Q02 — Full-Text Candidate Search
```text
Limit  (cost=21.51..21.51 rows=1 width=760) (actual time=0.013..0.014 rows=0.00 loops=1)
  Buffers: shared hit=4
  ->  Sort  (cost=21.51..21.51 rows=1 width=760) (actual time=0.013..0.013 rows=0.00 loops=1)
        Sort Key: updated_at DESC
        Sort Method: quicksort  Memory: 25kB
        Buffers: shared hit=4
        ->  Bitmap Heap Scan on candidate_profile  (cost=17.23..21.50 rows=1 width=760) (actual time=0.011..0.011 rows=0.00 loops=1)
              Recheck Cond: (to_tsvector('simple'::regconfig, (((COALESCE(full_name, ''::character varying))::text || ' '::text) || (COALESCE(headline, ''::character varying))::text)) @@ '''software'' & ''engineer'''::tsquery)
              Buffers: shared hit=4
              ->  Bitmap Index Scan on idx_candidate_profile_name  (cost=0.00..17.23 rows=1 width=0) (actual time=0.008..0.008 rows=0.00 loops=1)
                    Index Cond: (to_tsvector('simple'::regconfig, (((COALESCE(full_name, ''::character varying))::text || ' '::text) || (COALESCE(headline, ''::character varying))::text)) @@ '''software'' & ''engineer'''::tsquery)
                    Index Searches: 1
                    Buffers: shared hit=4
Planning Time: 0.096 ms
Execution Time: 0.029 ms
```

### Q05 (Demo Recruiter) — Assigned Jobs & Application Counts
```text
Limit  (cost=18.16..18.17 rows=2 width=442) (actual time=0.054..0.055 rows=1.00 loops=1)
  Buffers: shared hit=6
  ->  Sort  (cost=18.16..18.17 rows=2 width=442) (actual time=0.053..0.054 rows=1.00 loops=1)
        Sort Key: (count(a.id)) DESC
        Sort Method: quicksort  Memory: 25kB
        Buffers: shared hit=6
        ->  GroupAggregate  (cost=0.43..18.15 rows=2 width=442) (actual time=0.036..0.036 rows=1.00 loops=1)
              Group Key: j.id
              Buffers: shared hit=6
              ->  Nested Loop Left Join  (cost=0.43..18.12 rows=2 width=450) (actual time=0.031..0.033 rows=1.00 loops=1)
                    Buffers: shared hit=6
                    ->  Nested Loop  (cost=0.29..16.72 rows=1 width=434) (actual time=0.025..0.026 rows=1.00 loops=1)
                          Buffers: shared hit=4
                          ->  Index Only Scan using uq_job_team_member_active on job_team_member tm  (cost=0.14..8.17 rows=1 width=16) (actual time=0.016..0.017 rows=1.00 loops=1)
                                Index Cond: (user_account_id = '00000000-0000-4000-8000-000000000005'::uuid)
                                Heap Fetches: 1
                                Index Searches: 1
                                Buffers: shared hit=2
                          ->  Index Scan using job_requirement_id_tenant_id_key on job_requirement j  (cost=0.14..8.16 rows=1 width=434) (actual time=0.007..0.007 rows=1.00 loops=1)
                                Index Cond: (id = tm.job_requirement_id)
                                Index Searches: 1
                                Buffers: shared hit=2
                    ->  Index Scan using idx_application_job_status_time on application a  (cost=0.15..1.38 rows=2 width=32) (actual time=0.006..0.006 rows=1.00 loops=1)
                          Index Cond: (job_requirement_id = j.id)
                          Index Searches: 1
                          Buffers: shared hit=2
Planning Time: 0.225 ms
Execution Time: 0.093 ms
```

### Q08 — Open Gig Requests
```text
Limit  (cost=0.14..8.16 rows=1 width=454) (actual time=0.011..0.020 rows=1.00 loops=1)
  Buffers: shared hit=3
  ->  Index Scan using idx_gig_request_public_open on gig_request  (cost=0.14..8.16 rows=1 width=454) (actual time=0.010..0.019 rows=1.00 loops=1)
        Index Cond: (start_at > now())
        Index Searches: 1
        Buffers: shared hit=3
Planning Time: 0.055 ms
Execution Time: 0.031 ms
```

## Next Scale Verification Steps

1. Run `seed/scale_seed.sql` (starting at safe defaults `100,000` candidates / `10,000` jobs / `500,000` applications) on an **isolated local PostgreSQL 18 or dedicated paid benchmark branch** — never on `production` or `talentra-dev-ksai`.
2. Re-run `benchmarks/benchmark_runner.py` (5–10 warm runs per query) to capture p50/p95/p99 and verify `Q01`, `Q07`, and `Q12` transition cleanly to index scans at volume.

## December 22, 2026 partial laptop benchmark

The 21:18 IST capture for talentra_bench recorded 3,100,000 of 5,000,000 target applications, 1,000,000 distinct scale applicants, 1,000,000 profiles and 100,000 jobs. The capture found zero invalid links, zero jobs without active team assignments and zero applications without any status history. These checks do not prove complete event histories.

Twelve owner-context EXPLAIN ANALYZE cases ran once for warm-up and five times for measurement. The slowest, Q05 recruiter job counts, measured 71,384.972 ms median and 73,050.666 ms p95. Inspect the plan before selecting a rewrite or index. Five observations are insufficient for a stable tail-latency estimate. See frontend/app/benchmark/results.json for the aggregate results. The unfinished visibility grant seed means a near-zero university lookup cannot establish production performance.

The separate talentra_restore_qa log recorded 26 migrations and successful process exits for the demo, grant and test steps including application_mart. The log did not retain individual SELECT results or production authorization evidence.
