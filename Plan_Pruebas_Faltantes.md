# Plan de Ejecución para Completar Requisitos de Rendimiento y Escalamiento

Este plan detalla los pasos necesarios para cubrir los puntos faltantes de la rúbrica en **Tournament Services** (ASP.NET Core + PostgreSQL 16 + Locust + Kubernetes `kind`), asegurando que todas las corridas sean comparables bajo una misma línea base.

---

## Prerrequisitos y Preparación del Entorno

Antes de iniciar las mediciones:
1. Verificar que el clúster `kind` y `Metrics Server` estén activos (`kubectl top pods` debe devolver CPU y memoria sin errores).
2. Asegurar que la API en modo **Baseline** tenga la bandera `QueryOptimization:Enabled=false` (sin índice compuesto en BD o usando la rama/configuración baseline) y **1 sola réplica** (`replicas: 1`).
3. Confirmar que el escenario de Locust ejercite el flujo real (idealmente `--scenario full`, que incluye creación, `matches/generate`, `simulate`, `standings` y `knockout`), y exportar siempre los resultados en CSV (`--csv=evidencias/run_name`) para obtener latencias **por cada endpoint**.

---

## Fase 1: Identificar Concurrencia de Degradación al 60% (Requisito 1)

**Objetivo:** Encontrar el número máximo de usuarios concurrentes ($U_{60\%}$) en el que el rendimiento de la API (1 réplica, modo baseline) se degrada al 60% respecto a su rendimiento nominal (o donde el *throughput* cae / la latencia aumenta en un 40% sobre el valor estable de baja carga).

### Pasos
1. **Medición nominal (referencia sin saturación):**
   - Correr Locust con carga ligera (ej. `5` usuarios, `60 s`) contra 1 réplica en modo baseline.
   - Registrar la latencia mediana base ($L_{\text{base}}$) y el *throughput* por usuario.
2. **Prueba de estrés escalonada (rampa):**
   - Ejecutar corridas incrementales de usuarios concurrentes (ej. `10, 20, 40, 60, 80, 100...` usuarios, `90–120 s` por escalón) con `QueryOptimization:Enabled=false` y 1 réplica.
   - En paralelo, capturar el uso de CPU y memoria cada 5 segundos:
     ```bash
     while true; do
       date +"%H:%M:%S" >> evidencias/cpu_stress.log
       kubectl top pods -l app=tournament-api >> evidencias/cpu_stress.log
       sleep 5
     done
     ```
3. **Determinar $U_{60\%}$:**
   - Identificar el escalón donde el rendimiento efectivo cae al 60% (por ejemplo, cuando el tiempo de respuesta p95/mediano se degrada significativamente, el *throughput* deja de escalar linealmente o la tasa de errores/saturación de CPU supera el umbral crítico).
   - Documentar el valor exacto de $U_{60\%}$.

### Métricas obligatorias a guardar (por escalón)
- **Uso de CPU** (milicores `m` y `%` respecto al *request*/*limit* del pod).
- **Tiempo de respuesta por cada API** (p50, p95, p99 y promedio por ruta, extraídos de `*_stats.csv` de Locust).
- **Peticiones por segundo (req/s)** agregadas y por endpoint.
- **Métricas complementarias:** tasa de errores HTTP (`4xx`/`5xx`), uso de memoria del pod y peticiones en vuelo (`http_requests_in_flight` de `/metrics`).

---

## Fase 2: Fijar la Base de Referencia al 80% (Requisito 2)

**Objetivo:** Establecer una carga reproducible equivalente al **80% de $U_{60\%}$** ($U_{\text{base}} = \lfloor 0.80 \times U_{60\%} \rfloor$) que servirá como referencia única para todas las comparaciones posteriores.

### Pasos
1. Calcular $U_{\text{base}} = 0.80 \times U_{60\%}$ (por ejemplo, si $U_{60\%} = 50$ usuarios, entonces $U_{\text{base}} = 40$ usuarios).
2. Ejecutar una corrida limpia de **Baseline** con:
   - **Réplicas:** 1
   - **Modo:** `QueryOptimization:Enabled=false` (sin índice compuesto)
   - **Carga:** $U_{\text{base}}$ usuarios, duración fija (`120 s` o `180 s`), escenario `full`.
3. Guardar los resultados en `evidencias/baseline_80pct/`:
   - CSV de Locust (`_stats.csv`, `_stats_history.csv`).
   - Log de `kubectl top pods` (CPU promedio y pico).
   - Captura/exportación de Prometheus (`/metrics`).

---

## Fase 3: Validar Optimizaciones de BD bajo la Carga al 80% (Requisito 3)

**Objetivo:** Repetir la prueba de carga exacta de la Fase 2 ahora con las optimizaciones de base de datos y código activas, y comparar contra la base de referencia.

### Pasos
1. Activar las optimizaciones:
   - Aplicar el índice compuesto `IX_matches_TournamentId_Round` en PostgreSQL.
   - Configurar `QueryOptimization:Enabled=true` (filtrado `Round` en SQL + `AddRange`).
   - Mantener **1 sola réplica** para aislar el efecto de la optimización de BD/código.
2. Correr Locust con **exactamente los mismos parámetros** de la Fase 2 ($U_{\text{base}}$ usuarios, misma duración, mismo escenario `full`).
3. Guardar los resultados en `evidencias/optimized_1replica_80pct/`.
4. **Comparar contra el Baseline (Fase 2):**
   - Delta de CPU (%).
   - Delta de req/s (%).
   - Delta de latencia (p50/p95) por endpoint (especialmente `matches/generate`, `standings`, `simulate` y `knockout`).
   - Mantener como evidencia complementaria los resultados ya obtenidos de `EXPLAIN (ANALYZE, BUFFERS)` sobre 300k filas.

---

## Fase 4: Actualizar Pods y Escalar Horizontalmente a 2, 3 y 4 Réplicas (Requisito 4)

**Objetivo:** Configurar el despliegue en `kind` para soportar de 2 a 4 réplicas con recursos bien definidos y balanceo real de tráfico.

### Pasos
1. **Revisar `resources` en el Deployment:**
   - Asegurar `requests` y `limits` explícitos (ej. `cpu: 100m`, `memory: 256Mi` en requests; `cpu: 500m`, `memory: 512Mi` en limits) para que `kubectl top` y HPA reporten porcentajes consistentes.
2. **Evitar sesgo de `port-forward`:**
   - Exponer el servicio mediante `NodePort` (o Ingress) en `kind` en lugar de `kubectl port-forward`, ya que `port-forward` fija la conexión TCP a un solo pod y no distribuye la carga entre las 2–4 réplicas.
3. **Configurar escalamiento (2, 3 y 4 réplicas):**
   - **Opción A (pruebas controladas por número de réplicas):** Escalar manualmente el Deployment para medir cada nivel de forma aislada (`kubectl scale deployment tournament-api --replicas=2`, luego `3`, luego `4`).
   - **Opción B (HPA automático):** Configurar `api-hpa.yml` con `minReplicas: 1`, `maxReplicas: 4` y umbral de CPU (ej. `40%`), y verificar con `kubectl get hpa -w` que el clúster escale hasta 4 réplicas bajo carga.
   - *Recomendación:* Usar **Opción A** para la tabla comparativa exacta (2 vs 3 vs 4 réplicas) y conservar la evidencia de **Opción B** (HPA) para demostrar el autoescalamiento dinámico.

---

## Fase 5: Corridas Adicionales (2, 3 y 4 Réplicas) y Comparación Final (Requisito 5)

**Objetivo:** Ejecutar la misma carga $U_{\text{base}}$ (80%) sobre 2, 3 y 4 réplicas optimizadas y comparar todas las métricas contra el baseline de 1 réplica.

### Pasos
1. Para cada configuración (`replicas=2`, `replicas=3`, `replicas=4`):
   - Verificar que todos los pods estén en estado `Ready` (`kubectl get pods`).
   - Ejecutar Locust con $U_{\text{base}}$ usuarios, misma duración y escenario `full`.
   - Registrar CPU y memoria por pod (`kubectl top pods`), req/s, tasa de errores y latencias por endpoint.
   - Guardar en `evidencias/optimized_2replicas_80pct/`, `..._3replicas_80pct/` y `..._4replicas_80pct/`.

### Tabla Comparativa Final para el Reporte IEEE

Llenar la siguiente tabla con los resultados obtenidos e integrarla en la Sección V/VI del reporte LaTeX:

| Configuración | Réplicas | Usuarios ($U_{\text{base}}$) | CPU Promedio / Pico | Throughput (req/s) | Latencia p50 / p95 (ms) | Errores HTTP | Mejora vs Baseline |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Baseline (Sin opt.) | 1 | $U_{\text{base}}$ | — | — | — | — | Ref. (1.0x) |
| Optimizado (BD+Code) | 1 | $U_{\text{base}}$ | — | — | — | — | — |
| Optimizado + Escala | 2 | $U_{\text{base}}$ | — | — | — | — | — |
| Optimizado + Escala | 3 | $U_{\text{base}}$ | — | — | — | — | — |
| Optimizado + Escala | 4 | $U_{\text{base}}$ | — | — | — | — | — |

*(Complementar con una tabla secundaria de latencia p95 desglosada por endpoint clave: `/teams`, `/tournaments`, `/groups`, `/matches/generate`, `/matches/simulate`, `/standings`, `/knockout`.)*

---

## Checklist Rápido de Actualización del Reporte LaTeX
- [ ] Agregar subsección de prueba de estrés y cálculo de $U_{60\%}$ y $U_{\text{base}}$ (80%) en la Sección III.
- [ ] Incluir tabla de latencias desglosadas por endpoint y métricas de CPU observadas.
- [ ] Reemplazar o complementar la Tabla VI (Locust `setup`) con los resultados del escenario `full` al 80%.
- [ ] Actualizar la Sección VI con la tabla comparativa de 1, 2, 3 y 4 réplicas bajo la misma carga $U_{\text{base}}$.
- [ ] Generar e insertar las gráficas actualizadas en los placeholders de Overleaf.