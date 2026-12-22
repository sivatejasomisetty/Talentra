#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?Set DATABASE_URL to the local benchmark database connection}"
export PGCLIENTENCODING=UTF8
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANDIDATES="${CANDIDATES:-1000000}"
JOBS="${JOBS:-100000}"
APPLICATIONS="${APPLICATIONS:-5000000}"
BATCH_SIZE="${BATCH_SIZE:-50000}"

if (( CANDIDATES < 1 || JOBS < 1 || APPLICATIONS < 1 || BATCH_SIZE < 1 )); then
    echo "Candidate, job, application, and batch counts must be positive" >&2
    exit 1
fi
if (( APPLICATIONS > CANDIDATES * 5 )); then
    echo "This seed maps at most five applications per candidate" >&2
    exit 1
fi

START_AT="${START_AT:-1}"
if ! [[ "$START_AT" =~ ^[1-9][0-9]{0,7}$ ]] || (( START_AT > APPLICATIONS )); then
    echo "Invalid START_AT" >&2
    exit 1
fi
if (( START_AT > 1 )); then
    if (( CANDIDATES != 1000000 || JOBS != 100000 || APPLICATIONS != 5000000 )); then
        echo "Resume requires the original laptop-scale parameters" >&2
        exit 1
    fi
    echo "Checking every application ID before the requested restart point"
    psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -v first="$START_AT" -f "$ROOT/benchmarks/check_resume.sql"
fi

for ((start = START_AT; start <= APPLICATIONS; start += BATCH_SIZE)); do
    end=$((start + BATCH_SIZE - 1))
    if (( end > APPLICATIONS )); then end="$APPLICATIONS"; fi
    echo "Loading synthetic applications ${start}-${end} of ${APPLICATIONS}"
    psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 \
        -v candidate_count="$CANDIDATES" \
        -v job_count="$JOBS" \
        -v application_start="$start" \
        -v application_end="$end" \
        -f "$ROOT/seed/scale_applications.sql"
done

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 \
    -v application_count="$APPLICATIONS" \
    -f "$ROOT/seed/scale_application_visibility_grants.sql"
