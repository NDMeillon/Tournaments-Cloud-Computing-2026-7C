#!/usr/bin/env python3
import json
import urllib.request

def main():
    with open("evidencias/metricas/fase3-grafana-dashboard.json", encoding="utf-8") as handle:
        dashboard = json.load(handle)
    data = json.dumps(dashboard).encode()
    request = urllib.request.Request(
        "http://127.0.0.1:3000/api/dashboards/db",
        data=data,
        method="POST",
    )
    request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        body = json.loads(response.read().decode())
        print(response.status, body.get("url"), body.get("status"))

if __name__ == "__main__":
    main()
