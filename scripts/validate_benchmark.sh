#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?Set DATABASE_URL to the local benchmark database connection}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANDIDATES="${CANDIDATES:-1000000}"
JOBS="${JOBS:-100000}"
APPLICATIONS="${APPLICATIONS:-5000000}"

"$ROOT/scripts/run_business_tests.sh"

echo "Checking exact synthetic benchmark counts and relationships"
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 \
    -v candidate_count="$CANDIDATES" \
    -v job_count="$JOBS" \
    -v application_count="$APPLICATIONS" \
    -f "$ROOT/tests/benchmark_integrity.sql"

echo "Reporting final row counts"
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$ROOT/benchmarks/row_counts.sql"

echo "Business and benchmark integrity checks passed."
