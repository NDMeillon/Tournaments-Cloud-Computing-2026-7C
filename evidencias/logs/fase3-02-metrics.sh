#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== apply metrics-server v0.7.2 ====="
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml
echo "EXIT_APPLY=$?"
echo "===== patch insecure tls ====="
kubectl -n kube-system patch deployment metrics-server --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
echo "EXIT_PATCH=$?"
kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s
echo "EXIT_ROLL=$?"
kubectl wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=180s
echo "EXIT_WAIT=$?"
echo "===== top before hpa ====="
sleep 15
kubectl top nodes
echo "EXIT_TOP_NODES=$?"
kubectl top pods -n tournaments
echo "EXIT_TOP_PODS=$?"
echo "===== apply hpa ====="
kubectl apply -f kindKitStarter/kubernetes/api-hpa.yml
echo "EXIT_HPA=$?"
sleep 10
kubectl get hpa -n tournaments
echo "EXIT_GET_HPA=$?"
kubectl -n kube-system get deploy metrics-server -o jsonpath="{.spec.template.spec.containers[0].image}{\"\n\"}"
echo
echo "EXIT_IMAGE=$?"