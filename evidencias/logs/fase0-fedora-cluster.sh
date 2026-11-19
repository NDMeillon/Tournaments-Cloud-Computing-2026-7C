#!/bin/bash
set +e
export PATH="$PATH:$HOME/.local/bin:/usr/local/bin:/usr/local/sbin"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== find kubectl ====="
find /usr /home /opt /usr/local -name 'kubectl' -type f 2>/dev/null
echo "EXIT_FIND_KUBECTL=$?"
echo "===== kubeconfig ====="
ls -la "$HOME/.kube" 2>&1
echo "===== podman ps ====="
podman ps --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}' 2>&1
echo "EXIT_PODMAN_PS=$?"
for c in dev kind prd qa; do
  echo "===== kind get nodes --name $c ====="
  kind get nodes --name "$c" 2>&1
  echo "EXIT_NODES_$c=$?"
  echo "===== kubeconfig server $c ====="
  kind get kubeconfig --name "$c" 2>/dev/null | awk '/server:|current-context:|name: /{print}'
done
echo "===== rpm kubectl ====="
rpm -q kubectl kubernetes-client 2>&1
echo "===== professor clones ====="
find "$HOME" -maxdepth 3 -type d \( -iname '*tournament*' -o -iname '*kind*' \) 2>/dev/null
