#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "===== sql ====="
kubectl -n tournaments exec -i tournament-db-0 -- psql -U tournament_svc -d tournament_db < evidencias/sql/fase3-grafana-reduccion.sql
echo "EXIT_SQL=$?"
echo "===== grafana ====="
python3 evidencias/logs/fase3-grafana-query.py
echo "EXIT_GRAFANA=$?"
