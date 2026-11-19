#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== tables ====="
kubectl -n tournaments exec tournament-db-0 -- psql -U tournament_svc -d tournament_db -c "\dt"
echo "EXIT_DT=$?"
echo "===== migration history ====="
kubectl -n tournaments exec tournament-db-0 -- psql -U tournament_svc -d tournament_db -c "SELECT \"MigrationId\" FROM \"__EFMigrationsHistory\" ORDER BY 1;"
echo "EXIT_HIST=$?"