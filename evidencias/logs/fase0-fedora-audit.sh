#!/bin/bash
set +e
echo "TIMESTAMP=$(date --iso-8601=seconds 2>/dev/null || date)"
echo "===== uname -a ====="
uname -a
echo "EXIT_UNAME=$?"
echo "===== kind get clusters ====="
kind get clusters
echo "EXIT_KIND=$?"
echo "===== kubectl config current-context ====="
kubectl config current-context
echo "EXIT_CONTEXT=$?"
echo "===== kubectl get nodes -o wide ====="
kubectl get nodes -o wide
echo "EXIT_NODES=$?"
echo "===== kubectl get storageclass ====="
kubectl get storageclass
echo "EXIT_STORAGECLASS=$?"
echo "===== kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa ====="
kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa
echo "EXIT_RESOURCES=$?"
echo "===== podman --version ====="
podman --version
echo "EXIT_PODMAN=$?"
echo "===== dotnet --info ====="
dotnet --info
echo "EXIT_DOTNET=$?"
echo "===== which ====="
command -v kind; command -v kubectl; command -v podman; command -v dotnet; command -v docker
echo "===== professor readme candidates ====="
find "$HOME" /mnt/c/Users/aledo/source /mnt/c/Users/aledo/Downloads -maxdepth 4 -iname 'README*.md' \( -path '*tournament*' -o -path '*Tournament*' -o -path '*kind*' \) 2>/dev/null
echo "EXIT_FIND=$?"
