# Resumen final de rendimiento y escalamiento

Generado: 2026-12-06T07:10:15.078667+00:00

## Carga de referencia

- **U60:** 20 usuarios.
- **Ubase (80 %):** 16 usuarios.
- **Nominal:** 5 usuarios, 56.528 req/s, p95 79.0 ms.
- Escenario `full`: 32 equipos, 496 partidos de round-robin, score por partido, standings y knockout.
- Timeout de request: 240 s; stop-timeout: 300 s.

## Tabla comparativa principal

| Configuración | Réplicas | Nodos API | Throughput (req/s) | p50 / p95 / p99 (ms) | Errores HTTP | Mejora vs Baseline |
| :--- | :---: | :--- | ---: | :---: | :---: | :---: |
| Baseline (sin opt.) | 1 | kind-worker2 | 63.12 | 190 / 300 / 420 | 0 | 1.00x |
| Optimizado (BD+código) | 1 | kind-worker2 | 86.86 | 180 / 290 / 420 | 0 | 1.38x |
| Optimizado + escala | 2 | kind-worker2, kind-worker | 115.77 | 100 / 230 / 330 | 0 | 1.83x |
| Optimizado + escala | 3 | kind-worker, kind-worker2, kind-worker | 125.27 | 110 / 220 / 370 | 0 | 1.99x |
| Optimizado + escala | 4 | kind-worker, kind-worker2, kind-worker2, kind-worker | 130.35 | 100 / 210 / 310 | 0 | 2.06x |

## Latencias por endpoint y CPU

| Configuración | generate p50/p95 (ms) | score p50/p95 (ms) | standings p95 (ms) | knockout p95 (ms) | Escenario p50/p95 (s) | CPU API total avg/pico (m) | CPU API/pod avg (m) | CPU BD avg/pico (m) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Baseline (sin opt.) 1r | 37000 / 39000 | 190 / 300 | 300 | 500 | 141 / 145 | 442 / 500 | 442 | 322 / 425 |
| Optimizado (BD+código) 1r | 940 / 1500 | 190 / 290 | 270 | 460 | 101 / 105 | 431 / 498 | 431 | 388 / 494 |
| Optimizado + escala 2r | 1100 / 1600 | 110 / 220 | 230 | 340 | 60 / 94 | 924 / 985 | 462 | 634 / 780 |
| Optimizado + escala 3r | 1500 / 2800 | 110 / 220 | 210 | 420 | 67 / 86 | 1096 / 1273 | 365 | 670 / 829 |
| Optimizado + escala 4r | 1600 / 2300 | 110 / 200 | 220 | 320 | 61 / 78 | 1168 / 1305 | 292 | 709 / 838 |

## Tabla secundaria: p95 por endpoint (ms)

| Configuración | /teams | /tournaments | /groups | /matches/generate | score (sustituto /simulate) | /standings | /knockout |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Baseline 1r | 140 | 150 | 180 | 39000 | 300 | 300 | 500 |
| Optimizado 1r | 120 | 180 | 200 | 1500 | 290 | 270 | 460 |
| Optimizado 2r | 120 | 91 | 120 | 1600 | 220 | 230 | 340 |
| Optimizado 3r | 150 | 77 | 200 | 2800 | 220 | 210 | 420 |
| Optimizado 4r | 120 | 71 | 130 | 2300 | 200 | 220 | 320 |

## HPA (Opción B)

- Corrida `05-hpa-40u-120s`: 40 usuarios, 120s, HPA objetivo 40% CPU.
- Réplicas: 1 → 4; llegó a 4 réplicas a los ~50 s (CPU observada antes: 436%/40%).
- Resultado: 22981 requests, 1 error(es), 86.91 req/s, p50 450 ms, p95 670 ms.
- Nota: 1 error 500 en matches/generate durante el scale-up; 0.0043%.

## Observaciones

- La optimización de BD/código reduce `matches/generate` de ~37 s a ~0.94 s (≈39x) y el escenario completo de ~141 s a ~101 s con 1 réplica.
- El escalamiento mejora throughput hasta 4 réplicas: 87 → 116 → 126 → 131 req/s; eficiencia vs 1 réplica: 67 %, 48 % y 38 %. La ganancia se atenúa por la BD única.
- El p95 de `score` baja de 300 ms (baseline) a 200–220 ms con 2–4 réplicas.
- La BD pasa de ~322m a ~709m de CPU promedio y ~838m de pico con 4 réplicas; es el principal límite de escalamiento.
- Hay variabilidad entre corridas; la tendencia de throughput es monótona creciente, pero el p50 del escenario de 2r (60 s) fue menor que el de 3r (67 s).
- Las corridas descartadas se conservan en `03a-optimizado-1r-80-frio` y `04a-optimizado-2r-80-sin-spread`.

## Evidencia

- Rampa U60: `evidencias/rendimiento/01-rampa-u60/`.
- Baseline 80 %: `evidencias/rendimiento/02-baseline-80/`.
- Optimizado 1 réplica: `evidencias/rendimiento/03-optimizado-1r-80/`.
- Escalamiento 2/3/4 réplicas: `evidencias/rendimiento/04-optimizado-{2,3,4}r-80/`.
- HPA: `evidencias/rendimiento/05-hpa-40u-120s/`.
