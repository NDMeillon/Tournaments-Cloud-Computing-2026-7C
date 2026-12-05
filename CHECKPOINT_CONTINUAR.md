# Checkpoint — COMPLETADO 5 Dic 2026 (~15:45 PT)

El trabajo pendiente del checkpoint anterior ya se cerró. Para el reporte usa:

- **`DESGLOSE_PROYECTO_FINAL.md`** (números reales en §3.5)
- **`evidencias/metricas/fase5-resultados.json`**
- **`evidencias/imagenes/fase5-*.png`**
- **`evidencias/README.md`** (índice fase 5)

## Hallazgos clave

| Prueba | Baseline | Optimizado | Mejora |
| :--- | :--- | :--- | :--- |
| EXPLAIN selectivo 300k | 21.156 ms | 10.249 ms | −51.6 % |
| Generate 496 partidos | 815.4 ms | 73.7 ms | −91 % (11.1×) |
| Locust setup 90 s | 0 errores | 0 errores | ~39 req/s ambos |
| HPA (fase 3) | — | 1→3 réplicas | 304.98 req/s |

## Opcional si quieres más adelante

- Reparar Podman y correr `kind.yml` multi-nodo + `scripts/kind-multinode-load.sh`.
- Grafana brew en `:3000` (admin/admin); Prometheus en `:9090`.
- API estable: publicar y correr el DLL (`dotnet publish` → `dotnet TournamentServices.Api.dll`) con `ASPNETCORE_URLS=http://0.0.0.0:8080`.
