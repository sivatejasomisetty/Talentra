#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?Set DATABASE_URL to a local demo or benchmark database connection}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

tests=(
    functional_smoke.sql
    business_workflow_smoke.sql
    rls_isolation.sql
    concurrency_and_integrity.sql
    gig_overlap_test.sql
    campus_integrity_smoke.sql
    audit_event_isolation.sql
)

for test_file in "${tests[@]}"; do
    echo "Running business test: $test_file"
    psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$ROOT/tests/$test_file"
done

echo "Business test suite completed successfully."
