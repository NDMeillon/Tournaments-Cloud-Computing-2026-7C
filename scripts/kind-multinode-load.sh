#!/usr/bin/env bash
# Carga contra el Service NodePort y captura métricas por nodo/réplica.
# Requiere clúster kind con workers (kind.yml de la raíz) y Metrics Server.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ROOT}/evidencias/metricas"
NS=tournaments
mkdir -p "${OUT}"

API_HOST="${API_HOST:-http://localhost:8080}"
LOCUST_BIN="${LOCUST_BIN:-${HOME}/.venvs/tournaments-load/bin/locust}"
USERS="${USERS:-8}"
RUNTIME="${RUNTIME:-120s}"

{
  echo "=== nodes ==="
  kubectl get nodes -o wide
  echo
  echo "=== pods (antes) ==="
  kubectl -n "$NS" get pods -o wide
  echo
  echo "=== hpa (antes) ==="
  kubectl -n "$NS" get hpa
} | tee "${OUT}/fase5-nodes-before.txt"

if [[ -x "${LOCUST_BIN}" ]]; then
  "${LOCUST_BIN}" -f "${ROOT}/load_test/locustfile.py" \
    --host "${API_HOST}" \
    --headless --users "${USERS}" --spawn-rate 2 --run-time "${RUNTIME}" \
    --teams-per-tournament 8 \
    --csv "${OUT}/fase5-nodes-locust" \
    --html "${OUT}/fase5-nodes-locust.html" &
  LOCUST_PID=$!
else
  echo "Locust no instalado; solo se capturan top/HPA durante 60s."
  LOCUST_PID=""
  sleep 60 &
  LOCUST_PID=$!
fi

: > "${OUT}/fase5-nodes-during.txt"
for _ in 1 2 3 4 5 6; do
  {
    date -u +"--- %Y-%m-%dT%H:%M:%SZ ---"
    kubectl top nodes || true
    kubectl -n "$NS" top pods || true
    kubectl -n "$NS" get pods -o wide
    kubectl -n "$NS" get hpa
  } >> "${OUT}/fase5-nodes-during.txt"
  sleep 20
done

wait "${LOCUST_PID}" || true

{
  echo "=== pods (después) ==="
  kubectl -n "$NS" get pods -o wide
  echo
  echo "=== hpa (después) ==="
  kubectl -n "$NS" describe hpa tournaments-api || true
  echo
  echo "=== top nodes ==="
  kubectl top nodes || true
} | tee "${OUT}/fase5-nodes-after.txt"

echo "Evidencias en ${OUT}/fase5-nodes-*.txt"
