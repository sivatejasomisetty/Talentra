#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?Set DATABASE_URL to the direct PostgreSQL connection string (do not commit it)}"
command -v psql >/dev/null 2>&1 || { echo "psql is required" >&2; exit 1; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
through=""
if (( $# )); then
  [[ $# == 2 && "$1" == "--through" && "${2:-}" =~ ^V[0-9]{3}$ ]] || { echo "Expected --through Vnnn" >&2; exit 1; }
  through="$2"
  versions=("$ROOT"/migrations/"$through"__*.sql)
  [[ ${#versions[@]} == 1 && -f "${versions[0]}" ]] || { echo "Unknown or duplicate version" >&2; exit 1; }
fi
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "CREATE TABLE IF NOT EXISTS public.tal_schema_migration (version varchar(20) PRIMARY KEY, file_name text NOT NULL, checksum char(64) NOT NULL, installed_at timestamptz NOT NULL DEFAULT now());"

shopt -s nullglob
files=("$ROOT"/migrations/V*.sql)
((${#files[@]} > 0)) || { echo "No migrations found" >&2; exit 1; }
for file in "${files[@]}"; do
  base="$(basename "$file")"
  version="${base%%__*}"
  if [[ -n "$through" && "$version" > "$through" ]]; then break; fi
  checksum="$(sha256sum "$file" | awk '{print $1}')"
  previous="$(psql "$DATABASE_URL" -X -Atq -c "SELECT checksum FROM public.tal_schema_migration WHERE version='${version}'")"
  if [[ -n "$previous" ]]; then
    [[ "$previous" == "$checksum" ]] || { echo "Checksum changed for applied migration $version. Create a new migration; do not edit history." >&2; exit 1; }
    echo "SKIP $base"
    continue
  fi
  echo "APPLY $base"
  {
    printf 'BEGIN;\n'
    cat "$file"
    printf "\nINSERT INTO public.tal_schema_migration(version,file_name,checksum) VALUES ('%s','%s','%s');\nCOMMIT;\n" "$version" "$base" "$checksum"
  } | psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1
 done
 echo "Requested Talentra migrations are applied."
