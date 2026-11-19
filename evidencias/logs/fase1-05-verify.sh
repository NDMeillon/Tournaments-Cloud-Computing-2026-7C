#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== apply config ====="
kubectl apply -f kindKitStarter/kubernetes/app-config.yml
echo "EXIT_APPLY=$?"
kubectl -n tournaments rollout restart deployment/tournaments-api
echo "EXIT_RESTART=$?"
kubectl -n tournaments rollout status deployment/tournaments-api --timeout=180s
echo "EXIT_ROLL=$?"
kubectl -n tournaments get pods -o wide
echo "===== port-forward ====="
kubectl -n tournaments port-forward service/tournaments-api 18080:8080 > /tmp/tournaments-pf.txt 2>&1 &
PF=$!
sleep 2
echo "PF_PID=$PF"
echo "===== health ====="
curl -sS -D - http://127.0.0.1:18080/health
echo
echo "EXIT_HEALTH=$?"
echo "===== teams ====="
curl -sS -D - http://127.0.0.1:18080/teams
echo
echo "EXIT_TEAMS=$?"
echo "===== create tournament ====="
curl -sS -D - -H "Content-Type: application/json" -d "{\"name\":\"Mundial evidencia\",\"format\":{\"maxTeamsPerGroup\":4,\"numberOfGroups\":2}}" http://127.0.0.1:18080/tournaments
echo
echo "EXIT_CREATE=$?"
echo "===== list tournaments ====="
curl -sS -D - http://127.0.0.1:18080/tournaments
echo
echo "EXIT_LIST=$?"
echo "===== row count ====="
kubectl -n tournaments exec tournament-db-0 -- psql -U tournament_svc -d tournament_db -c "SELECT COUNT(*) AS tournaments FROM tournaments;"
echo "EXIT_COUNT=$?"
kill $PF 2>/dev/null
wait $PF 2>/dev/null
echo "===== listen line ====="
kubectl -n tournaments logs deployment/tournaments-api --tail=30 | grep -E "listening|Urls|error|fail" 
echo "EXIT_GREP=$?"