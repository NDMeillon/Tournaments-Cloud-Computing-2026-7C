#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NS="${NS:-tournaments}"
CLUSTER_NAME="${CLUSTER_NAME:-kind}"
RECREATE=false
BUILD=true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --recreate) RECREATE=true; shift ;;
    --no-build) BUILD=false; shift ;;
    *) echo "Opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

if [[ "$RECREATE" == true ]]; then
  kind delete cluster --name "$CLUSTER_NAME"
fi

if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  kind create cluster --config "${ROOT}/kind.yml"
fi

if ! kubectl -n kube-system get deployment metrics-server >/dev/null 2>&1; then
  curl -sS -fL https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml \
    -o /tmp/metrics-server-components.yaml
  kubectl apply -f /tmp/metrics-server-components.yaml
  kubectl -n kube-system patch deployment metrics-server --type='json' \
    -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
  kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s
fi

if [[ "$BUILD" == true ]]; then
  podman build -t localhost/tournaments-api:dev -f "${ROOT}/Containerfile.api" "$ROOT"
fi
kind load docker-image localhost/tournaments-api:dev --name "$CLUSTER_NAME"

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "${ROOT}/kubernetes/postgres.yml"
kubectl -n "$NS" rollout status statefulset/tournament-db --timeout=180s
kubectl apply -f "${ROOT}/kubernetes/app-config.yml" -f "${ROOT}/kubernetes/api.yml"
kubectl -n "$NS" scale deployment/tournaments-api --replicas=1
kubectl -n "$NS" rollout status deployment/tournaments-api --timeout=240s

kubectl get nodes
kubectl -n "$NS" get pods -o wide
curl -sS -m 10 http://localhost:8080/health
echo
kubectl top pods -n "$NS"
