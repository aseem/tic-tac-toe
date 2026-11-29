# Database migrations

The database's structure (its *schema*) is managed by [Alembic](https://alembic.sqlalchemy.org/). Migration scripts live in `migrations/versions/` and are committed together with the model changes that need them.

**Never change the schema by hand, and don't use `create_all` outside of tests.** Every real database gets its structure from `alembic upgrade head`.

## How it works

- `db.py` holds the **models**: what the code expects the tables to look like.
- Each migration in `migrations/versions/` is **one schema change**, with an `upgrade()` and a `downgrade()`. Each one points to the previous one (`down_revision`), forming a chain.
- Each database has an `alembic_version` table holding **one id**: the last migration applied to *that* database.
- `alembic upgrade head` runs every migration after that id, in order. It's safe to run repeatedly.

Every environment has its own database, and therefore its own position in the chain:

| Database | Where | How it gets its schema |
|---|---|---|
| Local dev | `backend/games.db` | `uv run alembic upgrade head` |
| Production | Render Postgres | `alembic upgrade head` in the Render start command, on every deploy |
| Tests | In memory, new per test | `SQLModel.metadata.create_all` in the test fixture (thrown away after each test) |

## Changing the schema

1. **Edit the model** in `db.py`.
2. **Generate a migration** (run from `backend/`):
   ```bash
   uv run alembic revision --autogenerate -m "describe the change"
   ```
3. **Read the generated file and fix it.** Autogenerate is a first draft, not a final answer. In particular:
   - A new `nullable=False` column needs a `server_default=...`, or the upgrade fails on any table that already has rows.
   - Renames show up as a dropped column plus an added column, **which loses data**. Rewrite them as `op.alter_column(..., new_column_name=...)`.
4. **Test the upgrade on a copy of a database that has real rows**, not only on an empty one:
   ```bash
   cp games.db test-copy.db
   DATABASE_URL=sqlite:///test-copy.db uv run alembic upgrade head
   DATABASE_URL=sqlite:///test-copy.db uv run alembic downgrade -1   # check the undo works too
   rm test-copy.db
   ```
5. **Commit the model change and the migration together**, in the same commit.
6. **Apply it everywhere:** run `uv run alembic upgrade head` locally (`dev.sh` does this for you). Production applies it automatically on deploy.

## Commands

| Command | What it does |
|---|---|
| `uv run alembic upgrade head` | Apply every migration this database hasn't had yet |
| `uv run alembic downgrade -1` | Undo the most recent migration |
| `uv run alembic current` | Show which migration this database is at |
| `uv run alembic history` | List the whole chain |
| `uv run alembic stamp <id>` | Record that a database is at `<id>` **without running anything** (see below) |

All of these use `DATABASE_URL`, the same as the app does. Prefix a command with `DATABASE_URL=...` to point it at a different database.

## Stamping: for databases that existed before Alembic

A database whose tables were created some other way (for example, by `create_all`) has the tables but no `alembic_version`. Running `upgrade` on it would try to create those tables again and fail. Instead, stamp it **once**, with the id of the migration that matches what it actually contains:

```bash
uv run alembic stamp <id>
```

⚠️ Stamp the migration that matches the database's **real** structure, which isn't necessarily `head`. If you stamp a version the database hasn't actually reached, Alembic will skip migrations that never ran, and the app will crash on the missing columns.

## Gotchas

- `migrations/script.py.mako` must `import sqlmodel`. Generated migrations use `sqlmodel.sql.sqltypes.AutoString`, and without the import they fail with a `NameError`.
- `migrations/env.py` reads the URL from `db.DATABASE_URL`, so the Render guard in `db.py` applies to migrations too.
- A Python default on a model field (`mode: str = "human"`) only applies to rows **the app creates**. Existing rows get their value from the migration's `server_default`.
