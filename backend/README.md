# Backend README

## Setup
```bash
cd backend
npm ci  # browser sign-in, see ../docs/team_access.md
python -m pip install -e ".[dev]"
cp .env.example .env
# Edit .env with talentra_app pooled Neon URL and OIDC settings
uvicorn app.main:app --reload
```

## Notes
- `V001`–`V025` SQL migrations remain the sole authoritative schema source. The checked-in ERD metadata snapshot currently ends at V019.
- Never call `Base.metadata.create_all()` or run Alembic against Talentra tables.
- Never connect the runtime API using `neondb_owner`.
