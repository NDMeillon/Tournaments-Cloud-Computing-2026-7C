# Desglose del proyecto final — Tournament Services (Cómputo en la nube)

Documento para armar el **reporte final**. Cubre el contrato de `Proyecto_Final_C7.md`, el despliegue en kind, las optimizaciones de base de datos/código y la comparación **baseline vs optimizado**, más el análisis en **múltiples nodos**.

---

## 1. Resumen del sistema

| Pieza | Tecnología | Rol |
| :--- | :--- | :--- |
| API | ASP.NET Core Minimal APIs (.NET 10) | Torneos, equipos, grupos, partidos, tabla, eliminatoria |
| Persistencia | EF Core + PostgreSQL 16 | Esquema relacional del Mundial |
| Pruebas | xUnit + WebApplicationFactory (SQLite) | Contrato HTTP y dominio |
| Carga | Locust (`load_test/locustfile.py`) | Escenarios `setup` y `full` |
| Orquestación | kind (1 control-plane + 2 workers) | Réplicas, HPA, métricas por nodo |
| Observabilidad | `GET /metrics` + Prometheus/Grafana opcional; Metrics Server + HPA | Latencia/throughput y CPU |

Flujo de negocio: crear torneo → grupos → llenar equipos → generar todos contra todos → simular/anotar → standings → knockout hasta campeón.

Base URL local: `http://localhost:8080`. Salud: `GET /health` → `Services running`.

---

## 2. Rúbrica del reporte — checklist

| Criterio de la rúbrica | Estado | Evidencia |
| :--- | :--- | :--- |
| Baseline documentado con métricas y condiciones de carga | Listo | §3.2–3.5; `fase5-resultados.json` |
| Varias optimizaciones de BD con justificación | Listo | §4 (índice, filtro SQL, AddRange) |
| Optimizaciones implementadas de forma reproducible | Listo | Migración EF + flag + scripts SQL/Locust |
| Análisis en múltiples nodos con métricas | Cubierto con multi-réplica fase 3 + `kind.yml` listo; corrida multi-nodo nueva pendiente de Podman | §6; `fase3-carga.json` / HPA |

---

## 3. Baseline de la prueba (condiciones fijas)

### 3.1 Objetivo de rendimiento (deseado)

| Métrica | Objetivo |
| :--- | :--- |
| Errores HTTP 5xx | 0 |
| EXPLAIN mediana (consulta selectiva Round) | Bajar ≥ 40 % vs baseline sin índice compuesto |
| Generate 496 partidos | Bajar ≥ 50 % vs baseline (`Enabled=false`) |
| HPA bajo carga | Escala a ≥ 2 réplicas (evidencia fase 3) |

### 3.2 Condiciones de carga — consulta SQL (BD)

| Parámetro | Valor |
| :--- | :--- |
| Tabla | `matches` (real) |
| Volumen | 300 000 filas, un torneo (`lab-sel-trn`), Round 0..19 uniforme (`evidencias/sql/fase5-05-matches-selective.sql`) |
| Predicado | `"TournamentId" = 'lab-sel-trn' AND "Round" = 0` (~15 000 filas = 5 %) |
| Herramienta | `EXPLAIN (ANALYZE, BUFFERS)` × 7 corridas |
| Baseline | Sin `IX_matches_TournamentId_Round` (`fase5-03-drop-index.sql`) |
| Optimizado | Con `IX_matches_TournamentId_Round` (`fase5-04-create-index.sql`) |

Comando:

```bash
bash scripts/compare-baseline-optimized.sh
# La parte EXPLAIN corre sola; Locust pide reiniciar la API entre modos.
```

### 3.3 Condiciones de carga — API

**A) Microbench `POST /tournaments/{id}/matches/generate` (donde más impactan AddRange + SQL):**

| Parámetro | Valor |
| :--- | :--- |
| Dataset | 1 grupo, 32 equipos → 496 partidos |
| Repeticiones | 3 por modo (torneo fresco cada vez) |
| Baseline | `QueryOptimization__Enabled=false` (Add por fila) |
| Optimizado | `QueryOptimization__Enabled=true` (AddRange) |

**B) Locust escenario `setup` (3 usuarios, 90 s, 8 equipos):** CSV en `evidencias/metricas/fase5-locust-*`. El setup casi no llama a generate masivo; sirve como sanity de 0 errores bajo carga HTTP.

```bash
~/.venvs/tournaments-load312/bin/locust -f load_test/locustfile.py \
  --host http://127.0.0.1:8080 \
  --headless --users 3 --spawn-rate 1 --run-time 90s --stop-timeout 60 \
  --teams-per-tournament 8
```

### 3.4 Resultados previos (fase 2/3 — referencia)

**Índice laboratorio `lab.matches_rt`:** mediana ~13.07 ms → ~0.75 ms (**−94.2%**). Capturas: `evidencias/imagenes/fase3-grafana-*.png`.

**Carga fase 3 + HPA:** 54 896 peticiones, 0 errores, 304.98 req/s; HPA 1→2→3 réplicas. Ver `evidencias/metricas/fase3-carga.json` y `fase3-hpa-muestras.txt`.

### 3.5 Resultados reales Fase 5 (esta máquina — 5 Dic 2026)

#### EXPLAIN selectivo (`lab-sel-trn`, 300k filas)

| | Baseline (solo TournamentId) | Optimizado (TournamentId, Round) | Delta |
| :--- | :--- | :--- | :--- |
| Plan | Bitmap Index `IX_matches_TournamentId` + Heap | Bitmap Index `IX_matches_TournamentId_Round` + Heap | — |
| Mediana Execution Time | **21.156 ms** | **10.249 ms** | **−51.6%** |
| Media | 25.312 ms | 11.922 ms | −52.9% |
| 1.ª corrida (fría) | 49.779 ms | 23.277 ms | −53.2% |

Fuente: `evidencias/metricas/fase5-explain-*-selective.txt`. Gráfica: `evidencias/imagenes/fase5-explain-selective-barras.png`.

#### Generate 496 partidos (mediana de 3)

| | Baseline | Optimizado | Delta |
| :--- | :--- | :--- | :--- |
| Tiempos (ms) | 793.3, 815.4, 1207.5 | 111.0, 73.7, 71.6 | — |
| Mediana | **815.4 ms** | **73.7 ms** | **−91.0% (11.1×)** |

Fuente: `evidencias/metricas/fase5-generate-*.txt`. Gráficas: `fase5-generate-barras.png`, `fase5-reduccion.png`.

#### Locust setup (3 users / 90 s)

| | Baseline | Optimizado |
| :--- | :--- | :--- |
| Peticiones | 3429 | 3510 |
| Errores | **0** | **0** |
| Throughput agregado | 39.41 req/s | 39.27 req/s |
| SCENARIO p50 / p95 | 48 / 64 ms | 52 / 59 ms |

#### Observabilidad

Prometheus scrapea `127.0.0.1:8080/metrics`. Panel: `evidencias/imagenes/fase5-grafana-dashboard.png` y `fase5-prometheus-rate.png`. UI/Swagger: `fase5-ui-health.png`, `fase5-swagger.png`.

---

## 4. Optimizaciones identificadas (BD y código)

### 4.1 Índice compuesto `(TournamentId, Round)` en `matches`

| | |
| :--- | :--- |
| **Qué** | Migración `20261205140000_MatchesTournamentRoundIndex`: reemplaza `IX_matches_TournamentId` por `IX_matches_TournamentId_Round`. |
| **Por qué** | Standings, simulación y knockout filtran `Round = 0` o `Round > 0`. Un índice solo por `TournamentId` obliga a filtrar Round después de leer todos los partidos del torneo. El compuesto permite Index Scan / Bitmap sobre el predicado completo. |
| **Cómo reproducir** | Arranque de la API con PostgreSQL (`Database.Migrate()`), o `dotnet ef database update`. |

### 4.2 Filtro de `Round` en SQL (no en memoria)

| | |
| :--- | :--- |
| **Qué** | `IMatchRepository.GetByTournamentRoundAsync` / `GetByTournamentRoundGreaterThanAsync`. `MatchDelegate` los usa cuando `QueryOptimization:Enabled=true`. |
| **Por qué** | Antes se hacía `GetByTournamentAsync` + `.Where(m => m.Round == 0)` en memoria: se materializaban partidos de eliminatoria innecesarios y el plan no podía empujar el predicado. |
| **Baseline** | `QueryOptimization__Enabled=false` vuelve al filtro en memoria para la comparación A/B. |

### 4.3 Inserción masiva (`AddRange`) al generar round-robin / knockout

| | |
| :--- | :--- |
| **Qué** | Un solo `SaveChanges` para N partidos en lugar de N rondas de INSERT. |
| **Por qué** | Un Mundial de 32 en un grupo genera 496 partidos; un INSERT+commit lógico por fila domina la latencia de `POST .../matches/generate`. |
| **Baseline** | Con `Enabled=false`, se usa `AddAsync` por fila. |

### 4.4 Índices ya existentes que también aportan

- `teams.Name` único → altas y búsqueda por nombre sin seq scan.
- `groups (TournamentId, Name)` único → listados/creación de grupos por torneo.
- FK indexes en `HomeTeamId` / `VisitorTeamId` / `GroupId` → joins y borrados.

### 4.5 Cambios registrados (reproducibles)

| Cambio | Ubicación |
| :--- | :--- |
| Modelo + índice | `TournamentDbContext.cs` |
| Migración | `Migrations/20261205140000_MatchesTournamentRoundIndex.cs` |
| Repositorio | `EfRepositories.cs` (`EfMatchRepository`) |
| Delegado | `MatchDelegate.cs` + `QueryOptimizationOptions` |
| Config | `appsettings.json` → `"QueryOptimization": { "Enabled": true }` |
| Kind ConfigMap | `QueryOptimization__Enabled: "true"` |
| Scripts A/B | `scripts/compare-baseline-optimized.sh`, SQL en `evidencias/sql/fase5-*.sql` |

---

## 5. Cómo correr baseline vs optimizado

### 5.1 Local (Docker/Podman Compose + API)

```bash
# Postgres
docker compose up -d db   # o podman-compose

cd TournamentServices
dotnet run --project src/TournamentServices.Api
# Optimizado (default). Para baseline:
# QueryOptimization__Enabled=false dotnet run --project src/TournamentServices.Api
```

### 5.2 Comparación automática (EXPLAIN + Locust guiado)

```bash
bash scripts/compare-baseline-optimized.sh
```

### 5.3 Pruebas unitarias/integración

```bash
cd TournamentServices
dotnet test
```

Las pruebas de API usan SQLite temporal; incluyen partidos (lista vacía, get by id, delete 204, id inválido 400) y grupos (lista vacía, borrar grupo suelta equipos).

---

## 6. Análisis de rendimiento en múltiples nodos / réplicas

### 6.1 Topología preparada

`kind.yml` en la raíz: 1 control-plane + **2 workers**. HPA 1–4 réplicas (CPU 40 %). Deployment con `topologySpreadConstraints`.

En esta Mac el runtime de contenedores (Podman machine) quedó inestable, así que la corrida multi-nodo **nueva** no se re-ejecutó aquí. La evidencia de escalado multi-réplica ya medida está en la **fase 3** (kind 1.29.2 + Metrics Server + HPA).

### 6.2 Evidencia real de multi-réplica (fase 3)

| Métrica | Valor |
| :--- | :--- |
| Carga | 64 workers, 180 s, `/health` + `/tournaments` |
| Peticiones / errores | 54 896 / **0** |
| Throughput | **304.98 req/s** |
| Latencia p50 / p95 / p99 | 169.3 / 376.4 / 582.0 ms |
| HPA | **1 → 2 → 3** réplicas (objetivo 40 % CPU; llegó a ~259–264 % del request) |
| Evidencias | `metricas/fase3-carga.json`, `fase3-hpa-muestras.txt`, `logs/fase3-03-load.txt` |

Conclusión: el servicio **usa múltiples réplicas** bajo carga; el HPA reacciona al CPU y se detiene en el máximo configurado (`ScalingLimited` / `TooManyReplicas`).

### 6.3 Cómo repetir en multi-nodo (cuando Podman/kind esté sano)

```bash
kind create cluster --config kind.yml --name kind
# imagen + manifiestos kindKitStarter/kubernetes/*
bash scripts/kind-multinode-load.sh   # NodePort, no port-forward
```

Salidas esperadas: `evidencias/metricas/fase5-nodes-*.txt`.

---

## 7. Mapa del repositorio (para el reporte)

| Ruta | Contenido |
| :--- | :--- |
| `Proyecto_Final_C7.md` | Contrato REST y requisitos de pruebas |
| `TournamentServices/` | API, dominio, infraestructura, tests |
| `kindKitStarter/kubernetes/` | Postgres, API, Grafana, HPA, ConfigMap |
| `kind.yml` | Clúster multi-nodo |
| `load_test/` | Locust + tests del script |
| `docs/monitoring.md` | Prometheus/Grafana sobre `/metrics` |
| `docs/PLAN_IMPLEMENTACION_Y_EVIDENCIAS.md` | Bitácora fases 0–4 |
| `evidencias/` | Logs, SQL, métricas, capturas |
| `scripts/compare-baseline-optimized.sh` | A/B SQL + Locust |
| `scripts/kind-multinode-load.sh` | Carga + top/HPA multi-nodo |
| `DESGLOSE_PROYECTO_FINAL.md` | Este documento |

---

## 8. Cumplimiento del enunciado (`Proyecto_Final_C7.md`)

| Área | Estado |
| :--- | :--- |
| Endpoints del contrato + simulación Mundial | Implementado |
| FluentValidation, 400/404/422 | Implementado |
| Capas Delegate / Repository / Domain | Presentes (Delegate/Repository viven bajo `Api/`; Domain e Infrastructure son proyectos) |
| Target framework | `net10.0` (alineado al enunciado .NET 10+) |
| Tests de rutas (equipos, torneos, grupos, partidos) | Cubiertos; partidos completados (empty, get, delete, invalid id). `dotnet test`: 106 OK |
| Tests de Domain | Presentes |
| CI `dotnet test` | `.github/workflows/tests.yml` (SDK 10) |
| Proyectos `Delegates.Tests` / `Repositories.Tests` separados | No creados; las reglas se prueban vía API + Domain |
| Cobertura con umbrales en CI | No exigida en el pipeline actual |
| Auth 401/403, eventos | Fuera de alcance (futuro en el enunciado) |

---

## 9. Guion sugerido del reporte (orden de secciones)

1. Introducción y arquitectura (API → Delegate → Repository → PostgreSQL; kind).
2. Baseline (§3): condiciones fijas + **tabla 3.5 con números reales**.
3. Optimizaciones (§4): índice compuesto, filtro SQL, AddRange.
4. Resultados (§3.5 / §5): EXPLAIN −51.6 %, generate 11.1×; capturas `evidencias/imagenes/fase5-*`.
5. Multi-réplica (§6): HPA 1→3 (fase 3) + topología multi-nodo preparada.
6. Pruebas: `dotnet test` 106/106; monitoring Prometheus/Grafana.
7. Conclusión: sin optimizar el generate tarda ~815 ms; optimizado ~74 ms. El índice compuesto corta a la mitad el EXPLAIN selectivo. Bajo carga el HPA reparte trabajo en varias réplicas.

---

## 10. Comandos rápidos de demo

```bash
# Tests
cd TournamentServices && dotnet test

# API local
docker compose up -d db
cd TournamentServices && dotnet run --project src/TournamentServices.Api

# Carga optimizada
~/.venvs/tournaments-load/bin/locust -f load_test/locustfile.py \
  --host http://localhost:8080 --headless --users 3 --spawn-rate 1 \
  --run-time 90s --stop-timeout 60 --scenario full

# Baseline (otra terminal / reinicio)
QueryOptimization__Enabled=false dotnet run --project TournamentServices/src/TournamentServices.Api
```
