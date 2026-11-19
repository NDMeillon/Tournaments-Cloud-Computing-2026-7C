#!/bin/bash
set +e
out=/mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C/evidencias/logs/fase0-24-ns-tournaments.txt
{
  echo "TIMESTAMP=$(date --iso-8601=seconds)"
  echo "===== kubectl get ns tournaments ====="
  podman exec kind-control-plane kubectl get ns tournaments
  echo "EXIT=$?"
} > "$out" 2>&1