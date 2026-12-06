#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_ROOT="${OUT_ROOT:-${ROOT}/evidencias/rendimiento/01-rampa-u60}"
USERS_LIST="${USERS_LIST:-10 20 40 60 80 100 120}"
DURATION="${DURATION:-90s}"
NOMINAL_USERS="${NOMINAL_USERS:-5}"
NOMINAL_DURATION="${NOMINAL_DURATION:-60s}"
SCENARIO="${SCENARIO:-setup}"
TEAMS_PER_TOURNAMENT="${TEAMS_PER_TOURNAMENT:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --users) USERS_LIST="$2"; shift 2 ;;
    --duration) DURATION="$2"; shift 2 ;;
    --nominal-users) NOMINAL_USERS="$2"; shift 2 ;;
    --nominal-duration) NOMINAL_DURATION="$2"; shift 2 ;;
    --scenario) SCENARIO="$2"; shift 2 ;;
    --teams-per-tournament) TEAMS_PER_TOURNAMENT="$2"; shift 2 ;;
    --out) OUT_ROOT="$2"; shift 2 ;;
    *) echo "Opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUT_ROOT"

echo "== Nominal: ${NOMINAL_USERS} usuarios / ${NOMINAL_DURATION} =="
OUT="${OUT_ROOT}/nominal-${NOMINAL_USERS}u" TEAMS_PER_TOURNAMENT="$TEAMS_PER_TOURNAMENT" \
  "${ROOT}/scripts/perf-run.sh" "nominal-${NOMINAL_USERS}u" "$NOMINAL_USERS" "$NOMINAL_DURATION" "$SCENARIO" baseline

for users in $USERS_LIST; do
  printf -v label '%03d' "$users"
  echo "== Rampa: ${users} usuarios / ${DURATION} =="
  OUT="${OUT_ROOT}/u${label}" TEAMS_PER_TOURNAMENT="$TEAMS_PER_TOURNAMENT" \
    "${ROOT}/scripts/perf-run.sh" "u${label}" "$users" "$DURATION" "$SCENARIO" baseline
done

python3 "${ROOT}/scripts/perf-summarize.py" ramp "$OUT_ROOT" \
  --nominal "${OUT_ROOT}/nominal-${NOMINAL_USERS}u"

echo "Resumen de rampa en ${OUT_ROOT}/resumen-u60.json"
