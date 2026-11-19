#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== before ====="
podman ps -a --filter name=kind-control-plane --format "{{.Names}} | {{.Status}}"
echo "===== start ====="
podman start kind-control-plane
echo "EXIT_START=$?"
ready=1
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  echo "===== nodes attempt $i ====="
  kubectl get nodes
  ready=$?
  echo "EXIT_NODES=$ready"
  if [ "$ready" -eq 0 ]; then
    break
  fi
  sleep 5
done
echo "===== pods ====="
kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa -o wide
echo "EXIT_PODS=$?"