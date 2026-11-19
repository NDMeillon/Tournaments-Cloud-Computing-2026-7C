#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== podman save ====="
podman save --format docker-archive -o /tmp/tournaments-api-dev.tar localhost/tournaments-api:dev
echo "EXIT_SAVE=$?"
echo "===== kind load ====="
kind load image-archive /tmp/tournaments-api-dev.tar --name kind
echo "EXIT_LOAD=$?"
rm -f /tmp/tournaments-api-dev.tar
echo "===== namespace ====="
kubectl create namespace tournaments --dry-run=client -o yaml | kubectl apply -f -
echo "EXIT_NS=$?"
echo "===== postgres ====="
kubectl apply -f kindKitStarter/kubernetes/postgres.yml
echo "EXIT_PG=$?"
kubectl -n tournaments rollout status statefulset/tournament-db --timeout=180s
echo "EXIT_PG_ROLL=$?"
echo "===== config and api ====="
kubectl apply -f kindKitStarter/kubernetes/app-config.yml
echo "EXIT_CM=$?"
kubectl apply -f kindKitStarter/kubernetes/api.yml
echo "EXIT_API=$?"
kubectl -n tournaments rollout status deployment/tournaments-api --timeout=180s
echo "EXIT_API_ROLL=$?"
echo "===== resources ====="
kubectl -n tournaments get pods,svc,deploy,statefulset,pvc -o wide
echo "EXIT_GET=$?"