#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== hpa now ====="
kubectl -n tournaments get hpa
kubectl -n tournaments get pods -l app=tournaments-api --no-headers
echo "EXIT_HPA=$?"
echo "===== namespaces ====="
kubectl get ns
echo "EXIT_NS=$?"
echo "===== extra workloads ====="
kubectl get pods -A | grep -Ei "activemq|artemis|prometheus|grafana|tempo|jenkins|consumer" || echo "NONE"
echo "===== jenkins ====="
command -v jenkins || echo "NO_JENKINS"
echo "===== podman images of interest ====="
podman images --format "{{.Repository}}:{{.Tag}}" | grep -Ei "consumer|activemq|prom|grafana|tempo" || echo "NONE"
echo "===== node images ====="
podman exec kind-control-plane crictl images | grep -Ei "consumer|activemq|prom|grafana|tempo|tournaments-api" || echo "NONE"
echo "DONE"