#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== hpa before ====="
for i in 1 2 3 4 5 6; do
  echo "----- wait $i -----"
  kubectl -n tournaments get hpa
  kubectl -n tournaments get pods -l app=tournaments-api --no-headers
  sleep 10
done
echo "===== port-forward ====="
kubectl -n tournaments port-forward service/tournaments-api 18080:8080 > /tmp/tournaments-pf-fase3.txt 2>&1 &
PF=$!
sleep 2
curl -sS -D - -o /tmp/health-body.txt --max-time 5 http://127.0.0.1:18080/health
echo
echo "EXIT_PRECHECK=$?"
echo "===== sampler ====="
(
  for i in $(seq 1 16); do
    echo "===== sample $i $(date --iso-8601=seconds) ====="
    kubectl -n tournaments get hpa
    kubectl top pods -n tournaments
    kubectl -n tournaments get pods -l app=tournaments-api --no-headers
    sleep 15
  done
) > evidencias/metricas/fase3-hpa-muestras.txt 2>&1 &
SAMPLER=$!
echo "SAMPLER=$SAMPLER PF=$PF"
echo "===== load ====="
python3 evidencias/logs/fase3-load.py > evidencias/metricas/fase3-carga.json
echo "EXIT_LOAD=$?"
echo "===== after load, keep sampling ====="
wait $SAMPLER
echo "EXIT_SAMPLER=$?"
echo "===== describe hpa ====="
kubectl -n tournaments describe hpa tournaments-api
echo "EXIT_DESCRIBE=$?"
kill $PF 2>/dev/null
wait $PF 2>/dev/null
echo "DONE"