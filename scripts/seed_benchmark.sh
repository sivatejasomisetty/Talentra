#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANDIDATES="${CANDIDATES:-100000}"
JOBS="${JOBS:-10000}"
APPLICATIONS="${APPLICATIONS:-500000}"
if (( CANDIDATES < 1 || JOBS < 1 || APPLICATIONS < 1 )); then echo "All row counts must be positive" >&2; exit 1; fi
if (( APPLICATIONS > CANDIDATES * 5 )); then echo "This seed maps at most five applications per candidate; APPLICATIONS must be <= CANDIDATES*5" >&2; exit 1; fi
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$ROOT/seed/benchmark_bootstrap.sql"
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -v candidate_count="$CANDIDATES" -v job_count="$JOBS" -v application_count="$APPLICATIONS" -f "$ROOT/seed/scale_seed.sql"
