#!/bin/bash
set -e
mkdir -p "$HOME/.local/bin"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
if ! command -v kubectl >/dev/null 2>&1; then
  curl -fsSL -o "$HOME/.local/bin/kubectl" https://dl.k8s.io/release/v1.29.2/bin/linux/amd64/kubectl
  chmod 755 "$HOME/.local/bin/kubectl"
fi
export PATH="$HOME/.local/bin:$PATH"
echo "===== kubectl version ====="
kubectl version --client
echo "===== kubectl get nodes ====="
kubectl get nodes -o wide
echo "EXIT_NODES=$?"