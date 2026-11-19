#!/usr/bin/env python3
import json
import urllib.request

def post(payload):
    data = json.dumps(payload).encode()
    request = urllib.request.Request("http://127.0.0.1:3000/api/ds/query", data=data, method="POST")
    request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read().decode())

with urllib.request.urlopen("http://127.0.0.1:3000/api/dashboards/uid/respuesta-indice", timeout=30) as response:
    dashboard = json.loads(response.read().decode())["dashboard"]

for panel in dashboard["panels"]:
    sql = panel["targets"][0]["rawSql"]
    print("---", panel["id"], panel["title"])
    print(sql)
    result = post({
        "from": "2026-11-19T02:36:38.000Z",
        "to": "2026-11-19T02:37:05.000Z",
        "queries": [{
            "refId": "A",
            "datasource": {"type": "grafana-postgresql-datasource", "uid": "tournament-db"},
            "rawSql": sql,
            "format": panel["targets"][0]["format"],
            "editorMode": "code",
            "rawQuery": True,
            "intervalMs": 1000,
            "maxDataPoints": 500,
        }],
    })
    frame = result["results"]["A"]
    print("error", frame.get("error"))
    frames = frame.get("frames") or []
    if frames:
        print("values", json.dumps(frames[0].get("data"), ensure_ascii=False)[:400])
