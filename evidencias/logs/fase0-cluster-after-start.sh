#!/bin/bash
set +e
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== podman ps kind-control-plane ====="
podman ps -a --filter name=kind-control-plane --format '{{.Names}} | {{.Status}}'
echo "EXIT_PS=$?"
echo "===== kind get kubeconfig server ====="
kind get kubeconfig --name kind | grep 'server:'
echo "EXIT_SERVER=$?"
ready=1
for i in 1 2 3 4 5 6; do
  echo "===== attempt $i kubectl get nodes ====="
  podman exec kind-control-plane kubectl get nodes -o wide
  ready=$?
  echo "EXIT_NODES=$ready"
  if [ "$ready" -eq 0 ]; then
    break
  fi
  sleep 5
done
echo "===== storageclass ====="
podman exec kind-control-plane kubectl get storageclass
echo "EXIT_STORAGECLASS=$?"
echo "===== namespace tournaments ====="
podman exec kind-control-plane kubectl get ns
echo "EXIT_NS=$?"
echo "===== tournaments resources ====="
podman exec kind-control-plane kubectl -n tournaments get pods,svc,deploy,statefulset,pvc,hpa
echo "EXIT_RESOURCES=$?"
echo "===== images on node ====="
podman exec kind-control-plane crictl images 2>/dev/null | head -n 40
echo "EXIT_IMAGES=$?"
