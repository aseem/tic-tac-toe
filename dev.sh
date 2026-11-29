#!/usr/bin/env bash
# Apply any pending database migrations, then start the backend and frontend
# dev servers together. If a migration fails, no servers start. Ctrl+C stops both.
#   Backend:  http://localhost:8000  (API docs at /docs)
#   Frontend: http://localhost:5173

# When this script exits for any reason, stop every process it started.
trap 'kill 0' EXIT

# Runs in the foreground (no &) so the schema is up to date before the backend starts.
echo "Applying database migrations..."
(cd backend && uv run alembic upgrade head) || { echo "❌ Database migration failed (see the error above). Servers not started."; exit 1;  }
(cd backend && uv run fastapi dev main.py) &
(cd frontend && npm run dev) &

wait
