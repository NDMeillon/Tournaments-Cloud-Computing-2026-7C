#!/usr/bin/env python3
import json
import subprocess
import time

QUERY = """
EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
SELECT count(*)
FROM lab.matches_rt
WHERE tournament_id = 'trn-0' AND round = 0;
"""


def psql(sql):
    completed = subprocess.run(
        [
            "kubectl", "-n", "tournaments", "exec", "-i", "tournament-db-0", "--",
            "psql", "-v", "ON_ERROR_STOP=1", "-U", "tournament_svc", "-d", "tournament_db",
            "-t", "-A",
        ],
        input=sql,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        raise SystemExit(completed.stderr.strip() or completed.stdout)
    return completed.stdout.strip()


def scan_node(node):
    if "Scan" in node.get("Node Type", ""):
        return node
    for child in node.get("Plans") or []:
        found = scan_node(child)
        if found:
            return found
    return node


def measure(phase):
    raw = psql(QUERY)
    plan = json.loads(raw)[0]
    execution_ms = float(plan["Execution Time"])
    scan = scan_node(plan["Plan"])
    shared_hit = int(scan.get("Shared Hit Blocks") or 0)
    plan_node = scan["Node Type"].replace("'", "")
    psql(
        "INSERT INTO lab.response_samples (phase, execution_ms, shared_hit, plan_node) "
        f"VALUES ('{phase}', {execution_ms}, {shared_hit}, '{plan_node}');"
    )
    print(f"{phase}\t{execution_ms:.3f}\t{plan_node}\tshared_hit={shared_hit}", flush=True)
    time.sleep(0.4)


def main():
    with open("evidencias/sql/fase3-grafana-muestras.sql", encoding="utf-8") as handle:
        psql(handle.read())
    print("SETUP_OK", flush=True)
    hits = psql(
        "SELECT count(*) || ' ' || count(*) FILTER (WHERE tournament_id = 'trn-0' AND round = 0) "
        "FROM lab.matches_rt;"
    )
    print(f"ROWS {hits}", flush=True)
    for _ in range(7):
        measure("sin_indice")
    psql(
        "CREATE INDEX matches_rt_tournament_round_idx ON lab.matches_rt (tournament_id, round); "
        "ANALYZE lab.matches_rt;"
    )
    print("INDEX_OK", flush=True)
    for _ in range(7):
        measure("con_indice")
    print(psql(
        "SELECT phase, count(*), round(percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms)::numeric, 3) "
        "FROM lab.response_samples GROUP BY phase ORDER BY min(measured_at);"
    ))
    print("MEASURE_DONE", flush=True)


if __name__ == "__main__":
    main()
