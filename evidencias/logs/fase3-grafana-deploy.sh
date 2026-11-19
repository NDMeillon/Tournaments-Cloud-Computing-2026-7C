#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
kubectl get nodes
echo "EXIT_NODES=$?"
kubectl apply -f kindKitStarter/kubernetes/grafana.yml
echo "EXIT_APPLY=$?"
kubectl -n tournaments rollout status deployment/grafana --timeout=180s
echo "EXIT_ROLL=$?"
kubectl -n tournaments get pods -l app=grafana -o wide
echo "EXIT_PODS=$?"
