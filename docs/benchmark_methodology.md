# Benchmark methodology and evidence template

## Required volumes

| Dataset | Candidate profiles | Job requirements | Applications |
|---|---:|---:|---:|
| Safe developer default | 100,000 | 10,000 | 500,000 |
| Docket laptop-scale target | 1,000,000 | 100,000 | 5,000,000 |
| Docket full-scale projection | 10,000,000 | 1,000,000 | 100,000,000 |

The third row is an extrapolation target, not a laptop load requirement. The full-scale projection must be based on measured query plans and observed index/storage growth; do not claim a measured result unless the rows were loaded and counted.

## Environment record

Capture before each run:

- PostgreSQL exact version, provider, cloud region, compute size and storage.
- CPU, RAM, free disk, OS, filesystem and local/remote network path.
- Row counts for core and secondary tables.
- Index list and whether statistics were refreshed with `ANALYZE`.
- Connection role (owner vs app role), RLS context, connection pooling mode.
- Warm/cold cache approach, number of warm-up runs and timed runs.
- Whether data and database were on the same host or remote.

## Execution protocol

1. Load data once in a clean benchmark database/branch.
2. Run `ANALYZE` (the seed does so at the end); record row counts.
3. Run the 12 queries in `benchmarks/benchmark_queries.sql` at least 5–10 times each after a warm-up.
4. Capture `EXPLAIN (ANALYZE, BUFFERS)` for each query. Keep the plans, not only the total time.
5. Calculate p50, p95 and p99 over the repeated `Execution Time` values. The supplied Python runner measures PostgreSQL's execution time reported by EXPLAIN, not network round-trip time.
6. Identify the first likely degradation: high rows removed, sequential scans, large sorts/hash aggregates, bitmap heap rechecks, poor selectivity, buffers read from disk, or RLS predicate overhead.
7. Change one index at a time. Re-run the same data, same query, same role and same cache protocol. Record before/after plan and latency.
8. Explain extrapolation assumptions from 1M/5M to 10M/100M. A simple linear row multiplier is not enough if index height, cache hit rate, join cardinality, sort spill or hot-tenant skew changes.

## Suggested index experiment

The core model already has indexes for job status/location, full-text job search, candidate full-text search, application-by-job/status/time, application-by-candidate/time, active recruiter assignment, and application visibility. Do not add every imaginable index: write amplification and storage grow with each index. Use a representative query, compare the plan with and without one candidate index on a copy of the benchmark database, and capture read latency plus seed/write impact.

## Evidence table (fill with measured values)

| Query | Purpose | Rows scanned / plan note | p50 ms | p95 ms | p99 ms | Index change | Before/after |
|---|---|---|---:|---:|---:|---|---|
| Q01 | Published job search | | | | | | |
| Q02 | Candidate full-text search | | | | | | |
| Q03 | Candidate application history | | | | | | |
| Q04 | Job pipeline counts | | | | | | |
| Q05 | Assigned recruiter jobs | | | | | | |
| Q06 | University visibility projection | | | | | | |
| Q07 | Accepted consultant sourcing | | | | | | |
| Q08 | Gig capacity browse | | | | | | |
| Q09 | Wallet ledger history | | | | | | |
| Q10 | Outbox polling | | | | | | |
| Q11 | Duplicate-name quality check | | | | | | |
| Q12 | Profile access history | | | | | | |

## Interpreting results

- A fast query on a tiny dataset does not prove it scales.
- A single `EXPLAIN` run does not prove p95 or p99.
- `EXPLAIN ANALYZE` executes the query; use it only for safe, read-only benchmark statements unless you explicitly intend side effects.
- Compare same hardware, role, query parameters, row counts and cache conditions.
- A shared cloud database is not a controlled benchmark lab. Do not compare latency measured under variable shared compute as if it were a hardware-controlled result.
