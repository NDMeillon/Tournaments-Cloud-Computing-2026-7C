#!/bin/bash
set +e
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== podman ps -a kind nodes ====="
podman ps -a --format '{{.Names}} | {{.Status}} | {{.Image}}' | grep -E 'control-plane|NAMES' 
echo "EXIT_PS=$?"
echo "===== kubeconfig contexts and servers ====="
grep -E 'current-context:|^- name:|cluster:|server:' "$HOME/.kube/config"
echo "EXIT_GREP=$?"
echo "===== kind node inspect kind ====="
podman inspect kind-control-plane --format '{{.State.Status}} started={{.State.StartedAt}} finished={{.State.FinishedAt}}' 2>&1
echo "===== kind node inspect dev prd qa ====="
for n in dev-control-plane prd-control-plane qa-control-plane; do
  podman inspect "$n" --format "$n {{.State.Status}} started={{.State.StartedAt}} finished={{.State.FinishedAt}}" 2>&1
done
