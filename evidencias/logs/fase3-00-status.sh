#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== podman ps kind ====="
podman ps -a --filter name=kind-control-plane --format "{{.Names}} | {{.Status}}"
echo "EXIT_PS=$?"
echo "===== nodes ====="
kubectl get nodes -o wide
echo "EXIT_NODES=$?"
echo "===== tournaments ====="
kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa
echo "EXIT_RES=$?"
echo "===== metrics apiservice ====="
kubectl get apiservice v1beta1.metrics.k8s.io
echo "EXIT_METRICS=$?"
echo "===== tools ====="
command -v hey; command -v ab; command -v vegeta; command -v python3; command -v curl; command -v jenkins
echo "EXIT_TOOLS=$?"