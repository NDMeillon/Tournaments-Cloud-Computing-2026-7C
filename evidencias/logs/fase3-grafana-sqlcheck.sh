#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "===== sql mediana ====="
kubectl -n tournaments exec -i tournament-db-0 -- psql -U tournament_svc -d tournament_db -c "WITH m AS (SELECT phase, percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms) AS med FROM lab.response_samples GROUP BY phase) SELECT round((1 - (SELECT med FROM m WHERE phase = '\''con_indice'\'') / (SELECT med FROM m WHERE phase = '\''sin_indice'\'')) * 100, 1) AS reduccion;"
echo "EXIT_SQL=$?"