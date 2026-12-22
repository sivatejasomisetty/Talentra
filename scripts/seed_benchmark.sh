#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL}"
export PGCLIENTENCODING=UTF8
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANDIDATES="${CANDIDATES:-10000}"
JOBS="${JOBS:-1000}"
APPLICATIONS="${APPLICATIONS:-50000}"
if (( CANDIDATES < 1 || JOBS < 1 || APPLICATIONS < 1 )); then echo "All row counts must be positive" >&2; exit 1; fi
if (( APPLICATIONS > CANDIDATES * 5 )); then echo "This seed maps at most five applications per candidate; APPLICATIONS must be <= CANDIDATES*5" >&2; exit 1; fi
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$ROOT/seed/benchmark_bootstrap.sql"
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -v candidate_count="$CANDIDATES" -v job_count="$JOBS" -v application_count=0 -f "$ROOT/seed/scale_seed.sql"
DATABASE_URL="$DATABASE_URL" CANDIDATES="$CANDIDATES" JOBS="$JOBS" APPLICATIONS="$APPLICATIONS" \
    "$ROOT/scripts/seed_benchmark_applications.sh"
