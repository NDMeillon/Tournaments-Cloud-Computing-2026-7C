#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="${NS:-tournaments}"
HOST="${HOST:-http://localhost:8080}"
LOCUST_BIN="${LOCUST_BIN:-${HOME}/.venvs/tournaments-load/bin/locust}"
SAMPLER_INTERVAL="${SAMPLER_INTERVAL:-5}"
TEAMS_PER_TOURNAMENT="${TEAMS_PER_TOURNAMENT:-}"
REQUEST_TIMEOUT="${REQUEST_TIMEOUT:-30}"
STOP_TIMEOUT="${STOP_TIMEOUT:-60}"
WARMUP="${WARMUP:-0}"
WARMUP_USERS="${WARMUP_USERS:-16}"
WARMUP_SPAWN_RATE="${WARMUP_SPAWN_RATE:-4}"

LABEL="${1:-}"
USERS="${2:-}"
DURATION="${3:-120s}"
SCENARIO="${4:-setup}"
MODE="${5:-keep}"

if [[ -z "$LABEL" || -z "$USERS" ]]; then
  echo "Uso: $0 <etiqueta> <usuarios> [duracion] [setup|full] [baseline|optimized|keep]" >&2
  exit 2
fi

if [[ ! -x "$LOCUST_BIN" ]]; then
  echo "Locust no encontrado en $LOCUST_BIN" >&2
  exit 3
fi

if [[ "$MODE" != "keep" ]]; then
  "${ROOT}/scripts/perf-prepare.sh" "$MODE"
fi

OUT="${OUT:-${ROOT}/evidencias/rendimiento/${LABEL}}"
mkdir -p "$OUT"
export LOCUST_REQUEST_TIMEOUT_SECONDS="$REQUEST_TIMEOUT"

SPAWN_RATE=$(( (USERS + 9) / 10 ))
if (( SPAWN_RATE < 1 )); then SPAWN_RATE=1; fi

echo "== Esperando API en ${HOST} =="
for _ in $(seq 1 30); do
  if curl -sS -m 3 "${HOST}/health" >/dev/null 2>&1; then break; fi
  sleep 2
done
curl -sS -m 5 -D "${OUT}/health-headers.txt" -o "${OUT}/health-body.txt" "${HOST}/health"

LOCUST_EXTRA=()
if [[ -n "$TEAMS_PER_TOURNAMENT" ]]; then
  LOCUST_EXTRA+=(--teams-per-tournament "$TEAMS_PER_TOURNAMENT")
fi

if (( WARMUP > 0 )); then
  mkdir -p "${OUT}/warmup"
  echo "== Calentamiento descartable: users=${WARMUP_USERS} duracion=${WARMUP}s escenario=${SCENARIO} =="
  set +e
  "$LOCUST_BIN" -f "${ROOT}/load_test/locustfile.py" \
    --host "$HOST" \
    --headless --users "$WARMUP_USERS" --spawn-rate "$WARMUP_SPAWN_RATE" \
    --run-time "${WARMUP}s" --stop-timeout 60 \
    --scenario "$SCENARIO" --only-summary \
    "${LOCUST_EXTRA[@]}" \
    --csv "${OUT}/warmup/locust" --html "${OUT}/warmup/locust.html" \
    > "${OUT}/warmup/console.txt" 2>&1
  WARMUP_EXIT=$?
  set -e
  echo "Calentamiento terminado (exit=${WARMUP_EXIT}); vaciando datos antes de medir"
  kubectl -n "$NS" exec statefulset/tournament-db -- \
    psql -U tournament_svc -d tournament_db -v ON_ERROR_STOP=1 \
    -c 'TRUNCATE TABLE matches, group_teams, groups, tournaments, teams RESTART IDENTITY CASCADE;' \
    >/dev/null
  sleep 2
fi

python3 - "$OUT/meta.json" "$LABEL" "$USERS" "$DURATION" "$SCENARIO" "$SPAWN_RATE" "$MODE" "$HOST" "$NS" "$ROOT" <<'PY'
import json
import os
import subprocess
import sys
from datetime import datetime, timezone

path, label, users, duration, scenario, spawn_rate, mode, host, ns, root = sys.argv[1:]

def kubectl(*args, default=""):
    try:
        return subprocess.check_output(["kubectl", *args], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return default

def db_scalar(query, default="unknown"):
    try:
        return subprocess.check_output(
            ["kubectl", "-n", ns, "exec", "statefulset/tournament-db", "--",
             "psql", "-U", "tournament_svc", "-d", "tournament_db", "-tAc", query],
            text=True, stderr=subprocess.DEVNULL,
        ).strip()
    except Exception:
        return default

replicas = kubectl("-n", ns, "get", "deployment", "tournaments-api", "-o", "jsonpath={.spec.replicas}", default="unknown")
image = kubectl("-n", ns, "get", "deployment", "tournaments-api", "-o", "jsonpath={.spec.template.spec.containers[0].image}", default="unknown")
api_node = kubectl("-n", ns, "get", "pods", "-l", "app=tournaments-api", "-o", "jsonpath={.items[0].spec.nodeName}", default="unknown")
api_nodes = kubectl("-n", ns, "get", "pods", "-l", "app=tournaments-api", "-o", "jsonpath={.items[*].spec.nodeName}", default="unknown")
db_node = kubectl("-n", ns, "get", "pod", "tournament-db-0", "-o", "jsonpath={.spec.nodeName}", default="unknown")
flag_json = kubectl("-n", ns, "get", "deployment", "tournaments-api", "-o", "json")
flag = "unknown"
if flag_json:
    try:
        doc = json.loads(flag_json)
        env = doc["spec"]["template"]["spec"]["containers"][0].get("env", [])
        flag = next((item.get("value") for item in env if item.get("name") == "QueryOptimization__Enabled"), "unknown")
    except Exception:
        pass
index_count = db_scalar("select count(*) from pg_indexes where tablename='matches' and indexname='IX_matches_TournamentId_Round';")
try:
    commit = subprocess.check_output(["git", "-C", root, "rev-parse", "--short", "HEAD"], text=True, stderr=subprocess.DEVNULL).strip()
except Exception:
    commit = "unknown"
replicas_ready = kubectl("-n", ns, "get", "pods", "-l", "app=tournaments-api", "-o", "jsonpath={.items[*].status.phase}", default="")

meta = {
    "label": label,
    "timestamp_utc": datetime.now(timezone.utc).isoformat(),
    "host": host,
    "users": int(users),
    "duration": duration,
    "scenario": scenario,
    "spawn_rate": int(spawn_rate),
    "request_timeout_s": float(os.environ.get("LOCUST_REQUEST_TIMEOUT_SECONDS", "30")),
    "requested_mode": mode,
    "query_optimization_enabled": flag,
    "composite_index_present": str(index_count).strip() == "1",
    "replicas": int(replicas) if str(replicas).isdigit() else replicas,
    "api_phases": replicas_ready,
    "api_node": api_node,
    "api_nodes": api_nodes.split(),
    "db_node": db_node,
    "image": image,
    "git_commit": commit,
}
with open(path, "w", encoding="utf-8") as handle:
    json.dump(meta, handle, indent=2, ensure_ascii=False)
    handle.write("\n")
PY

: > "${OUT}/muestras.txt"
sampler() {
  while true; do
    {
      echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) ==="
      kubectl -n "$NS" top pods 2>&1 || true
      kubectl -n "$NS" get hpa 2>&1 || true
      kubectl -n "$NS" get pods -o wide 2>&1 || true
      curl -sS --max-time 3 "${HOST}/metrics" 2>&1 || true
    } >> "${OUT}/muestras.txt"
    sleep "$SAMPLER_INTERVAL"
  done
}
sampler &
SAMPLER_PID=$!
cleanup() {
  kill "$SAMPLER_PID" >/dev/null 2>&1 || true
  wait "$SAMPLER_PID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "== Locust ${LABEL}: users=${USERS} duracion=${DURATION} escenario=${SCENARIO} spawn=${SPAWN_RATE} timeout=${REQUEST_TIMEOUT}s =="
set +e
"$LOCUST_BIN" -f "${ROOT}/load_test/locustfile.py" \
  --host "$HOST" \
  --headless --users "$USERS" --spawn-rate "$SPAWN_RATE" --run-time "$DURATION" \
  --stop-timeout "$STOP_TIMEOUT" --scenario "$SCENARIO" --only-summary \
  "${LOCUST_EXTRA[@]}" \
  --csv "${OUT}/locust" --html "${OUT}/locust.html" \
  2>&1 | tee "${OUT}/locust-console.txt"
LOCUST_EXIT=${PIPESTATUS[0]}
set -e

sleep "$SAMPLER_INTERVAL"
cleanup
trap - EXIT

{
  echo "=== estado final $(date -u +%Y-%m-%dT%H:%M:%SZ) ==="
  kubectl -n "$NS" get pods -o wide
  kubectl -n "$NS" top pods || true
  kubectl -n "$NS" get hpa || true
  kubectl -n "$NS" get svc tournaments-api || true
} > "${OUT}/estado-final.txt" 2>&1

python3 "${ROOT}/scripts/perf-summarize.py" run "$OUT" || true

echo "Resultados en ${OUT}"
exit "$LOCUST_EXIT"
