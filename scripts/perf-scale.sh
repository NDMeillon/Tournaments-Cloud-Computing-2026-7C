#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="${NS:-tournaments}"
REPLICAS="${1:-}"
PIN_NODE="${PIN_NODE:-}"

if [[ -z "$REPLICAS" || ! "$REPLICAS" =~ ^[1-9][0-9]*$ ]]; then
  echo "Uso: PIN_NODE=<nodo|none> $0 <numero_de_replicas>" >&2
  exit 2
fi

echo "== Desactivando HPA para evitar escalado automatico =="
kubectl -n "$NS" delete hpa tournaments-api --ignore-not-found

if [[ "$PIN_NODE" == "none" ]]; then
  echo "== Quitando nodeSelector de tournaments-api =="
  kubectl -n "$NS" patch deployment/tournaments-api --type merge \
    -p '{"spec":{"template":{"spec":{"nodeSelector":null}}}}' >/dev/null
elif [[ -n "$PIN_NODE" ]]; then
  echo "== Fijando tournaments-api al nodo ${PIN_NODE} =="
  kubectl -n "$NS" patch deployment/tournaments-api --type merge \
    -p "{\"spec\":{\"template\":{\"spec\":{\"nodeSelector\":{\"kubernetes.io/hostname\":\"${PIN_NODE}\"}}}}}" >/dev/null
fi

echo "== Escalando tournaments-api a ${REPLICAS} replicas =="
kubectl -n "$NS" scale deployment/tournaments-api --replicas="$REPLICAS"
kubectl -n "$NS" rollout status deployment/tournaments-api --timeout=240s

kubectl -n "$NS" get pods -l app=tournaments-api -o wide
