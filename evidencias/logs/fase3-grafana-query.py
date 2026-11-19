#!/usr/bin/env python3
import json
import urllib.request

sql = (
    "SELECT now() AS \"time\", "
    "((1 - med_after / med_before) * 100)::double precision AS \"Reduccion\" "
    "FROM (SELECT "
    "percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms) FILTER (WHERE phase = 'sin_indice') AS med_before, "
    "percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms) FILTER (WHERE phase = 'con_indice') AS med_after "
    "FROM lab.response_samples) s"
)
payload = {
    "from": "now-6h",
    "to": "now",
    "queries": [
        {
            "refId": "A",
            "datasource": {"type": "grafana-postgresql-datasource", "uid": "tournament-db"},
            "rawSql": sql,
            "format": "time_series",
            "editorMode": "code",
            "rawQuery": True,
        }
    ],
}
data = json.dumps(payload).encode()
request = urllib.request.Request("http://127.0.0.1:3000/api/ds/query", data=data, method="POST")
request.add_header("Content-Type", "application/json")
with urllib.request.urlopen(request, timeout=30) as response:
    body = json.loads(response.read().decode())
frame = body["results"]["A"]
print("status", frame.get("status"))
print("error", frame.get("error"))
frames = frame.get("frames") or []
print("frames", len(frames))
if frames:
    print(json.dumps(frames[0].get("schema"), ensure_ascii=False)[:800])
    print(json.dumps(frames[0].get("data"), ensure_ascii=False)[:800])
