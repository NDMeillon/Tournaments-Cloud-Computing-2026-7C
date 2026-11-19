#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
psql_file() {
  kubectl -n tournaments exec -i tournament-db-0 -- psql -v ON_ERROR_STOP=1 -U tournament_svc -d tournament_db
}
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== setup ====="
psql_file < evidencias/sql/fase2-01-datos.sql
echo "EXIT_SETUP=$?"
echo "===== count ====="
printf '%s\n' "SELECT count(*) AS rows, count(*) FILTER (WHERE tournament_id = 'trn-0' AND round = 0) AS hits FROM lab.matches_bench;" | psql_file
echo "EXIT_COUNT=$?"
for i in 1 2 3 4 5 6 7; do
  echo "===== BEFORE $i ====="
  psql_file < evidencias/sql/fase2-02-consulta.sql
  echo "EXIT_BEFORE_$i=$?"
done
echo "===== create index ====="
psql_file < evidencias/sql/fase2-03-indice.sql
echo "EXIT_INDEX=$?"
for i in 1 2 3 4 5 6 7; do
  echo "===== AFTER $i ====="
  psql_file < evidencias/sql/fase2-02-consulta.sql
  echo "EXIT_AFTER_$i=$?"
done
echo "===== lab indexes ====="
printf '%s\n' "SELECT indexname FROM pg_indexes WHERE schemaname = 'lab' ORDER BY 1;" | psql_file
echo "EXIT_IDXLIST=$?"