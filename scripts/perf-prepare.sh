#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="${NS:-tournaments}"
MODE="${1:-}"

if [[ "$MODE" != "baseline" && "$MODE" != "optimized" ]]; then
  echo "Uso: $0 <baseline|optimized>" >&2
  exit 2
fi

case "$MODE" in
  baseline)
    ENABLED=false
    INDEX_SQL="${ROOT}/evidencias/sql/fase5-03-drop-index.sql"
    ;;
  optimized)
    ENABLED=true
    INDEX_SQL="${ROOT}/evidencias/sql/fase5-04-create-index.sql"
    ;;
esac

PSQL=(kubectl -n "$NS" exec -i statefulset/tournament-db -- psql -U tournament_svc -d tournament_db -v ON_ERROR_STOP=1)

echo "== Modo ${MODE}: QueryOptimization__Enabled=${ENABLED} =="
kubectl -n "$NS" set env deployment/tournaments-api "QueryOptimization__Enabled=${ENABLED}" >/dev/null
kubectl -n "$NS" rollout status deployment/tournaments-api --timeout=180s

echo "== Reset de datos =="
"${PSQL[@]}" -c 'TRUNCATE TABLE matches, group_teams, groups, tournaments, teams RESTART IDENTITY CASCADE;'

echo "== Índice y configuración =="
"${PSQL[@]}" -f - < "$INDEX_SQL"

CURRENT_ENV="$(kubectl -n "$NS" get deployment tournaments-api -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="QueryOptimization__Enabled")].value}')"
INDEX_COUNT="$("${PSQL[@]}" -tAc "select count(*) from pg_indexes where tablename='matches' and indexname='IX_matches_TournamentId_Round';" | tr -d '[:space:]')"
echo "QueryOptimization__Enabled=${CURRENT_ENV}; indice_compuesto=${INDEX_COUNT}"
