# Monitoring the tournament API with Prometheus and Grafana

The API exposes Prometheus metrics at `GET /metrics` (plain text, no external
package). The load test in `load_test/` reads that endpoint every iteration, so
running both gives request throughput, latency, status codes, and the number of
in-flight requests for the same traffic.

## Metrics

All metrics are grouped by ASP.NET route template, so ids do not create
high-cardinality series.

| Metric | Type | Labels | Meaning |
| :--- | :--- | :--- | :--- |
| `http_requests_total` | counter | `method`, `route`, `status` | Requests handled |
| `http_request_duration_seconds_sum` | counter | `method`, `route`, `status` | Total request time |
| `http_request_duration_seconds_count` | counter | `method`, `route`, `status` | Timed requests |
| `http_requests_in_flight` | gauge | | Requests currently running |

The average duration for a route is
`http_request_duration_seconds_sum / http_request_duration_seconds_count`.
Because there are no histogram buckets, percentiles are not available; use
average latency and Locust's own percentiles together.

## Quick start (Docker or Podman Compose)

1. Start the API on the host at `http://localhost:8080` (see the repository
   README) and check `curl http://localhost:8080/metrics`.
2. Start Prometheus and Grafana:

   ```bash
   cd load_test/monitoring
   docker compose up -d
   # Podman: podman-compose up -d
   ```

3. Open:

   - Prometheus: <http://localhost:9090>
   - Grafana: <http://localhost:3000> (anonymous admin for local labs only)

   The `Prometheus` datasource and the **Tournaments API** dashboard are
   provisioned automatically. The dashboard is also at
   `http://localhost:3000/d/tournaments-api`.

4. Generate traffic:

   ```bash
   ~/.venvs/tournaments-load/bin/locust -f load_test/locustfile.py \
     --host http://localhost:8080 \
     --headless --users 5 --spawn-rate 1 --run-time 2m \
     --teams-per-tournament 8
   ```

5. Stop the stack:

   ```bash
   docker compose down
   # add -v to remove the Prometheus volume
   ```

`prometheus.yml` scrapes `host.docker.internal:8080`; the Compose file maps that
name to the host gateway on Linux Docker. With Podman, change the target to
`host.containers.internal:8080`. If the API runs inside kind, port-forward it to
the host first:

```bash
kubectl -n tournaments port-forward service/tournaments-api 8080:8080
```

Then the same scrape target works.

## Useful PromQL

```promql
# Requests per second overall
sum(rate(http_requests_total[1m]))

# Requests per second by route
sum by (route) (rate(http_requests_total[1m]))

# Average latency overall
sum(rate(http_request_duration_seconds_sum[1m]))
  / clamp_min(sum(rate(http_request_duration_seconds_count[1m])), 1)

# Average latency by route
sum by (route) (rate(http_request_duration_seconds_sum[1m]))
  / clamp_min(sum by (route) (rate(http_request_duration_seconds_count[1m])), 1)

# Server error rate
sum(rate(http_requests_total{status=~"5.."}[1m]))

# Slowest routes (average seconds over 5 minutes)
topk(5,
  sum by (route) (rate(http_request_duration_seconds_sum[5m]))
    / clamp_min(sum by (route) (rate(http_request_duration_seconds_count[5m])), 1)
)
```

## Notes

- The Compose stack is for a disposable local lab. Anonymous Grafana admin and a
  Prometheus with no authentication must not be exposed publicly.
- The existing `kindKitStarter/kubernetes/grafana.yml` reads timings from
  PostgreSQL; this stack is independent and reads the API's Prometheus endpoint.
- The API keeps counters in memory. They reset when the process restarts, which
  is expected for a Prometheus counter scrape target.
