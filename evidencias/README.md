# Evidencias

Bitácora reproducible del despliegue en kind. Cada archivo de `logs/` es salida real de un comando, con fecha y código de salida cuando el comando se lanzó desde Windows. Los scripts `.sh` son los comandos ejecutados dentro de Fedora.

No hay contraseñas, tokens ni kubeconfigs en esta carpeta.

## Estado de capturas

| Carpeta | Contenido |
| :--- | :--- |
| `logs/` | Salidas de las fases 0 a 4 |
| `imagenes/` | Fase 3 + **Fase 5** (barras, UI, Swagger, Locust, Prometheus/Grafana) |
| `metricas/` | Fase 2/3 + **Fase 5** (EXPLAIN, generate, Locust, `fase5-resultados.json`) |
| `sql/` | Laboratorio fase 2 + bench real `matches` fase 5 |

## Fase 5 (baseline vs optimizado — 5 Dic 2026)

| Evidencia | Qué demuestra |
| :--- | :--- |
| `sql/fase5-05-matches-selective.sql` / `fase5-06-consulta-selective.sql` | 300k filas, Round selectivo (5 %) |
| `sql/fase5-03-drop-index.sql` / `fase5-04-create-index.sql` | Alternar índice compuesto |
| `metricas/fase5-explain-*-selective.txt` | EXPLAIN ×7: mediana **21.16 → 10.25 ms (−51.6 %)** |
| `metricas/fase5-generate-*.txt` | Generate 496 partidos: mediana **815 → 74 ms (−91 %, 11.1×)** |
| `metricas/fase5-locust-*.csv` / `.html` | Locust setup 90 s, 0 errores |
| `metricas/fase5-resultados.json` | Resumen numérico para el reporte |
| `imagenes/fase5-explain-selective-barras.png` | Barras EXPLAIN |
| `imagenes/fase5-generate-barras.png` / `fase5-reduccion.png` | Barras generate + callout 91 % |
| `imagenes/fase5-ui-health.png` / `fase5-swagger.png` | UI y Swagger vivos |
| `imagenes/fase5-locust-*.png` | Reportes Locust |
| `imagenes/fase5-grafana-dashboard.png` / `fase5-prometheus-rate.png` | Monitoreo `/metrics` vía Prometheus |

Multi-réplica: ver fase 3 (`fase3-carga.json`, HPA 1→3). `kind.yml` multi-nodo listo; Podman inestable en esta Mac impidió re-correr kind hoy.

## Fase 3 y capturas

| Evidencia | Qué demuestra |
| :--- | :--- |
| `logs/fase3-02-metrics.txt` | Metrics Server v0.7.2 y HPA creado |
| `logs/fase3-03-load.txt` | Escalado a 2 y luego a 3 réplicas |
| `metricas/fase3-carga.json` | 54896 peticiones, 0 errores, 304.98 rps |
| `metricas/fase3-hpa-muestras.txt` | CPU y réplicas cada 15 segundos |
| `imagenes/fase3-ui-health.png` | La UI en el clúster, health 200 |
| `imagenes/fase3-swagger.png` | Swagger de la API desplegada |
| `imagenes/fase3-grafana-bajada.png` | Grafana: el tiempo cae al crear el índice |
| `imagenes/fase3-grafana-barras.png` | Mediana 13.070 ms frente a 0.754 ms |
| `imagenes/fase3-grafana-mediana.png` | Reducción de 94.2% |
| `logs/fase3-grafana-measure.txt` | Las 14 mediciones que alimentan Grafana |

## Fase 1

| Evidencia | Qué demuestra |
| :--- | :--- |
| `logs/fase1-01-build.txt` | Imagen construida, exit 0 |
| `logs/fase1-02-deploy.txt` | Postgres listo; el primer rollout de la API falló |
| `logs/fase1-03-api-logs.txt` | La API escuchaba en localhost |
| `logs/fase1-04-schema.txt` | Tablas EF y las dos migraciones |
| `logs/fase1-05-verify.txt` | Health, teams, alta de torneo y fila persistida |

## Fase 0

Fecha: 2026-11-12. Commit auditado: `733be4bb6b21bbac3dc2ea27440970e9bfd1b698`.

| Evidencia | Qué demuestra |
| :--- | :--- |
| `logs/fase0-01-git-status.txt` | Árbol limpio al empezar |
| `logs/fase0-02-git-log.txt` | HEAD `733be4b` |
| `logs/fase0-03-uname.txt` | La terminal de Cursor no tiene `uname` |
| `logs/fase0-10-dotnet-info.txt` | Windows, SDK 10.0.403 y runtime ASP.NET 9 |
| `logs/fase0-11-os.txt` y `logs/fase0-15-wsl-list.txt` | FedoraLinux-44 existe y estaba detenida |
| `logs/fase0-16-fedora-cluster.txt` | En Fedora: kind ve `dev`, `kind`, `prd`, `qa`; no hay `kubectl` de host |
| `logs/fase0-17-fedora-nodes.txt` | Los cuatro nodos estaban `Exited` |
| `logs/fase0-18-cluster-after-start.txt` | Tras `podman start kind-control-plane`: nodo Ready, Kubernetes 1.29.2, StorageClass `standard` |
| `logs/fase0-24-ns-tournaments.txt` | El namespace `tournaments` no existe |
