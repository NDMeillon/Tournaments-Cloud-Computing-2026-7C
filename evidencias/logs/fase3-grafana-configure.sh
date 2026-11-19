#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
conn=$(kubectl -n tournaments get configmap tournaments-app-config -o jsonpath='{.data.ConnectionStrings__DefaultConnection}')
GRAFANA_PG_PASSWORD=$(printf '%s' "$conn" | sed -n 's/.*Password=\([^;]*\).*/\1/p')
export GRAFANA_PG_PASSWORD
unset conn
python3 evidencias/logs/fase3-grafana-configure.py
echo "EXIT_CONFIGURE=$?"
unset GRAFANA_PG_PASSWORD
