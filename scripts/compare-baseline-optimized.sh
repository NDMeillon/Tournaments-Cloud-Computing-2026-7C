#!/usr/bin/env bash
# Compara baseline vs optimizado sobre PostgreSQL + Locust.
# Requisitos: API en :8080, Postgres accesible, Locust en ~/.venvs/tournaments-load
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ROOT}/evidencias/metricas"
mkdir -p "${OUT}"

PGHOST="${PGHOST:-localhost}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-tournament_svc}"
PGDATABASE="${PGDATABASE:-tournament_db}"
export PGPASSWORD="${PGPASSWORD:-password}"

API_HOST="${API_HOST:-http://localhost:8080}"
LOCUST_BIN="${LOCUST_BIN:-${HOME}/.venvs/tournaments-load/bin/locust}"
USERS="${USERS:-3}"
RUNTIME="${RUNTIME:-90s}"

psql_cmd() {
  psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 "$@"
}

echo "== Seed lab matches (300k) =="
psql_cmd -f "${ROOT}/evidencias/sql/fase5-01-matches-bench.sql" \
  | tee "${OUT}/fase5-seed.txt"

echo "== EXPLAIN baseline (sin índice compuesto) =="
psql_cmd -f "${ROOT}/evidencias/sql/fase5-03-drop-index.sql" >/dev/null
: > "${OUT}/fase5-explain-baseline.txt"
for i in 1 2 3 4 5 6 7; do
  echo "--- run $i ---" >> "${OUT}/fase5-explain-baseline.txt"
  psql_cmd -f "${ROOT}/evidencias/sql/fase5-02-consulta.sql" \
    >> "${OUT}/fase5-explain-baseline.txt"
done

echo "== EXPLAIN optimizado (con IX_matches_TournamentId_Round) =="
psql_cmd -f "${ROOT}/evidencias/sql/fase5-04-create-index.sql" >/dev/null
: > "${OUT}/fase5-explain-optimized.txt"
for i in 1 2 3 4 5 6 7; do
  echo "--- run $i ---" >> "${OUT}/fase5-explain-optimized.txt"
  psql_cmd -f "${ROOT}/evidencias/sql/fase5-02-consulta.sql" \
    >> "${OUT}/fase5-explain-optimized.txt"
done

if [[ ! -x "${LOCUST_BIN}" ]]; then
  echo "Locust no encontrado en ${LOCUST_BIN}; se omiten corridas HTTP."
  echo "EXPLAIN listo en ${OUT}/fase5-explain-*.txt"
  exit 0
fi

echo "== Locust baseline (QueryOptimization__Enabled=false) =="
echo "Reinicia la API con QueryOptimization__Enabled=false y pulsa Enter."
read -r _
"${LOCUST_BIN}" -f "${ROOT}/load_test/locustfile.py" \
  --host "${API_HOST}" \
  --headless --users "${USERS}" --spawn-rate 1 --run-time "${RUNTIME}" \
  --stop-timeout 60 --scenario full \
  --csv "${OUT}/fase5-locust-baseline" \
  --html "${OUT}/fase5-locust-baseline.html"

echo "== Locust optimizado (QueryOptimization__Enabled=true) =="
echo "Reinicia la API con QueryOptimization__Enabled=true (o default), vacía datos de carga si hace falta, y pulsa Enter."
read -r _
"${LOCUST_BIN}" -f "${ROOT}/load_test/locustfile.py" \
  --host "${API_HOST}" \
  --headless --users "${USERS}" --spawn-rate 1 --run-time "${RUNTIME}" \
  --stop-timeout 60 --scenario full \
  --csv "${OUT}/fase5-locust-optimized" \
  --html "${OUT}/fase5-locust-optimized.html"

echo "Listo. Resultados en ${OUT}/"
