#!/usr/bin/env python3
import json
import os
import urllib.request

BASE = "http://127.0.0.1:3000"
PASSWORD = os.environ["GRAFANA_PG_PASSWORD"]


def call(method, path, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    request = urllib.request.Request(BASE + path, data=data, method=method)
    request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        body = response.read().decode()
        print(f"{method} {path} {response.status}", flush=True)
        return json.loads(body) if body else {}


def main():
    datasource = {
        "name": "TournamentDB",
        "uid": "tournament-db",
        "type": "grafana-postgresql-datasource",
        "access": "proxy",
        "url": "tournament-db.tournaments.svc.cluster.local:5432",
        "user": "tournament_svc",
        "database": "tournament_db",
        "jsonData": {"sslmode": "disable", "postgresVersion": 1600, "timescaledb": False},
        "secureJsonData": {"password": PASSWORD},
    }
    created = call("POST", "/api/datasources", datasource)
    uid = created.get("datasource", {}).get("uid", "tournament-db")
    health = call("GET", f"/api/datasources/uid/{uid}/health")
    print("DATASOURCE_HEALTH", health.get("status"), health.get("message"), flush=True)
    with open("evidencias/metricas/fase3-grafana-dashboard.json", encoding="utf-8") as handle:
        dashboard = json.load(handle)
    saved = call("POST", "/api/dashboards/db", dashboard)
    print("DASHBOARD_URL", saved.get("url"), flush=True)
    call("PUT", "/api/org/preferences", {"homeDashboardUID": "respuesta-indice"})
    print("CONFIGURE_DONE", flush=True)


if __name__ == "__main__":
    main()
