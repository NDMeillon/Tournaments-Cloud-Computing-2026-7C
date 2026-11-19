#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== logs ====="
kubectl -n tournaments logs deployment/tournaments-api --tail=160
echo "EXIT_LOGS=$?"
echo "===== previous ====="
kubectl -n tournaments logs deployment/tournaments-api --previous --tail=80
echo "EXIT_PREV=$?"