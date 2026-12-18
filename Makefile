.PHONY: up down migrate seed-demo smoke rls bench counts
up:
	docker compose up -d

down:
	docker compose down

migrate:
	./scripts/apply_migrations.sh

seed-demo:
	./scripts/seed_demo.sh

smoke:
	psql "$(DATABASE_URL)" -X -v ON_ERROR_STOP=1 -f tests/functional_smoke.sql

rls:
	psql "$(DATABASE_URL)" -X -v ON_ERROR_STOP=1 -f tests/rls_isolation.sql

bench:
	psql "$(DATABASE_URL)" -X -v ON_ERROR_STOP=1 -f benchmarks/benchmark_queries.sql

counts:
	psql "$(DATABASE_URL)" -X -v ON_ERROR_STOP=1 -f benchmarks/row_counts.sql
