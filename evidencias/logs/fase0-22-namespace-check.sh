#!/bin/bash
set +e
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== get ns ====="
podman exec kind-control-plane kubectl get ns
echo "EXIT_NS=$?"
echo "===== get resources ====="
podman exec kind-control-plane kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa
echo "EXIT_RES=$?"
echo "===== git status from windows path ====="