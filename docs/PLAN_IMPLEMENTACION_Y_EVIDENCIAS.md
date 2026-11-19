# Plan de implementación y evidencias

Proyecto: Tournament Services, simulación del Mundial. API ASP.NET Core (.NET 9), EF Core y PostgreSQL 16. El esquema relacional del Mundial se conserva. No se usa el modelo UUID + JSONB del profesor.

Commit de partida: `733be4bb6b21bbac3dc2ea27440970e9bfd1b698` (`733be4b`, merge “Kubernetes praying”).

## Fase 0 — Auditoría (2026-11-12)

### Entorno real

La terminal de Cursor es PowerShell sobre Windows 10.0.26200. `uname`, `kind` y `podman` no existen ahí. `kubectl` 1.36.1 está instalado por Docker Desktop, sin contexto, y cae a `http://localhost:8080`, que rechaza la conexión. El daemon de Docker Desktop está detenido.

Fedora sí está en esta máquina, como WSL `FedoraLinux-44`. Al empezar la auditoría estaba **Stopped**. Se arrancó solo para ejecutar los comandos. Dentro de Fedora:

| Comando | Resultado |
| :--- | :--- |
| `uname -a` | Linux 6.18.33.2-microsoft-standard-WSL2, x86_64. Exit 0 |
| `podman --version` | 5.8.4. Exit 0 |
| `dotnet --info` | SDK y runtime 10.0.11. No hay runtime ASP.NET 9 en el host Fedora |
| `kind get clusters` | `dev`, `kind`, `prd`, `qa`. Exit 0 |
| `kubectl` en el host | No instalado. Exit 127 |
| `podman ps` | Ningún contenedor en ejecución |

Los cuatro nodos kind estaban `Exited`. El kubeconfig de Fedora tiene `current-context: kind-kind` y el API de ese clúster en `https://127.0.0.1:46573`. No se copió el kubeconfig al repositorio.

Para poder leer el clúster se ejecutó `podman start kind-control-plane`. No se borró ningún clúster, namespace ni volumen. `dev`, `qa` y `prd` siguen detenidos.

Después de arrancar solo `kind`:

- Nodo `kind-control-plane`: Ready, control-plane, Kubernetes **v1.29.2**, 8 días, Debian 12, containerd 1.7.13.
- StorageClass `standard` (default), provisioner `rancher.io/local-path`, reclaim Delete, binding WaitForFirstConsumer.
- Namespaces: `default`, `kube-node-lease`, `kube-public`, `kube-system`, `local-path-storage`.
- `kubectl get ns tournaments` → `NotFound`, exit 1.
- `crictl images` solo muestra imágenes de sistema de kind. No está `localhost/tournaments-api`.

El README del kit pide Kubernetes 1.31+ para la sección de HPA. Este clúster es 1.29.2. No se recrea: borrarlo perdería el nodo ya existente.

### Repositorio

Árbol limpio respecto de `origin/main` al inicio. HEAD es el merge del profesor, no una aplicación del kit.

La API lee `ConnectionStrings:DefaultConnection` y, si no hay `SqliteConnection`, aplica `Database.Migrate()` al arrancar. Las migraciones son `20261020033449_InitialCreate` y `20261105025000_WorldCupKnockout` (columna `Round`, sin columna `Type`). Índices ya definidos por EF: `teams.Name` único, `(groups.TournamentId, groups.Name)` único, y los índices de claves foráneas de `matches` y `group_teams`.

`docker-compose.yml` levanta Postgres 16 para desarrollo local. `Jenkinsfile` hace compose, build, `dotnet ef database update` y tests. No se ejecutó Jenkins. En el host Fedora el SDK es solo .NET 10, así que `dotnet test` de los proyectos `net9.0` no puede correr ahí sin el targeting pack de .NET 9. En Windows sí están el SDK 9 y ASP.NET 9.

`kindKitStarter/` contiene el Containerfile, `.containerignore` y los manifiestos de Postgres 16, ConfigMap, Deployment y HPA adaptados a esta API. Esos archivos no están aplicados. El commit `733be4b` dejó en la raíz otra familia de manifiestos: `Containerfile.api`, `kind.yml`, `database/db.yml`, `database/postgres.yml` (Postgres 17.6), `database/db_script.sql` (esquema JSONB) y `kubernetes/` con ActiveMQ, consumer, un Deployment sin probes y un ConfigMap `app-config` que también declara ActiveMQ y Tempo. La API no publica ni consume ActiveMQ.

### Pasos 1 a 4 del README de despliegue

El único README numerado de despliegue presente en disco es `kindKitStarter/README-FEDORA.md` (copia también en `Downloads/Tournaments-Fedora-Kind-Starter`). No hay un clone del repositorio del profesor en el home de Fedora ni en `source`. Esos cuatro pasos se juzgan por ejecución, no por la presencia de YAML.

| Paso | Estado | Prueba |
| :--- | :--- | :--- |
| 1. Preparar el clone y tener el kit junto al proyecto | Parcial | El repo está en `C:\Users\aledo\source\Tournaments-Cloud-Computing-2026-7C` y es visible en Fedora como `/mnt/c/...`. El kit sigue dentro de `kindKitStarter/` y no reemplazó los manifiestos del profesor |
| 2. Verificar el clúster | Parcial | `kind` lista cuatro clústeres. Al auditar estaban apagados. Tras arrancar `kind`, el nodo está Ready y hay StorageClass. `kubectl` no está en el host Fedora; se consultó con el `kubectl` de dentro del nodo |
| 3. Desplegar PostgreSQL 16 | Pendiente | El namespace `tournaments` no existe. No hay StatefulSet, Service ni PVC. `database/postgres.yml` usa Postgres 17.6 y no está aplicado |
| 4. Construir la imagen y cargarla en kind | Pendiente | El nodo no tiene imagen de la API. No hay Deployment |

### Capturas

No se generó ningún PNG. No hay Swagger, Grafana ni panel web del clúster sirviendo páginas, y una captura del escritorio de Windows mezclaría otras ventanas. Queda pendiente.

### Qué sigue

Fase 1: construir con `kindKitStarter/Containerfile`, cargar la imagen en el clúster `kind` y aplicar los manifiestos de ese kit. No hay Postgres previo que respaldar en este clúster.

## Fase 1 — Despliegue (2026-11-12)

Se usaron los archivos de `kindKitStarter/` sin copiarlos otra vez a la raíz. `kubectl` 1.29.2 quedó en `~/.local/bin` del usuario de Fedora. No se aplicó `db_script.sql` ni los manifiestos de ActiveMQ.

| Acción | Resultado |
| :--- | :--- |
| `podman build -f kindKitStarter/Containerfile` | Exit 0. Imagen `localhost/tournaments-api:dev`, 270 MB, id `6e308b54a0ae` |
| `kind load image-archive` al clúster `kind` | Exit 0 |
| Namespace `tournaments`, Postgres 16, ConfigMap y Deployment | Creados. PVC `data-tournament-db-0` Bound, 2Gi, StorageClass `standard` |
| Primer rollout de la API | Exit 1. El proceso escuchaba en `http://localhost:8080` y el probe no podía entrar por la IP del Pod |
| Corrección | `appsettings.json` define `Urls`. Esa clave gana sobre `ASPNETCORE_URLS`. El ConfigMap del kit ahora también define `Urls=http://0.0.0.0:8080` |
| Segundo rollout | Exit 0. Pod `1/1`. Log: `Now listening on: http://0.0.0.0:8080` |

PostgreSQL tenía ya las tablas `teams`, `tournaments`, `groups`, `matches`, `group_teams` y `__EFMigrationsHistory` con `InitialCreate` y `WorldCupKnockout`. EF las creó al arrancar. No se ejecutó el script JSONB.

Comprobación por `kubectl port-forward` a `127.0.0.1:18080` dentro de Fedora:

| Petición | Resultado |
| :--- | :--- |
| `GET /health` | 200, `Services running` |
| `GET /teams` | 200, `[]` |
| `POST /tournaments` | 201, `trn-6d97005d`, nombre `Mundial evidencia`, 4 equipos por grupo, 2 grupos |
| `GET /tournaments` | 200, el mismo torneo |
| `SELECT COUNT(*) FROM tournaments` | 1 |

Evidencias: `evidencias/logs/fase1-01-build.txt`, `fase1-02-deploy.txt`, `fase1-03-api-logs.txt`, `fase1-04-schema.txt`, `fase1-05-verify.txt`. Captura de navegador: pendiente; la prueba se hizo con curl dentro de Fedora.

## Fase 2 — Índice en tabla de laboratorio (2026-11-12)

No se tocó ningún índice ni columna de `teams`, `tournaments`, `groups`, `matches` ni `group_teams`. El experimento vive en el esquema `lab`, tabla `matches_bench`, 300000 filas. La consulta devuelve 187 filas (`tournament_id = 'trn-0' AND round = 0`). Se ejecutó `EXPLAIN (ANALYZE, BUFFERS)` siete veces antes del índice y siete veces después, con los mismos datos.

| | Sin índice secundario | Con `(tournament_id, round)` |
| :--- | :--- | :--- |
| Plan | Parallel Seq Scan | Bitmap Index Scan + Bitmap Heap Scan |
| Execution Time, las 7 | 12.333, 20.945, 13.817, 12.037, 19.964, 11.487, 13.207 ms | 0.769, 0.822, 0.842, 0.654, 0.775, 0.586, 0.834 ms |
| Mediana | 13.207 ms | 0.775 ms |
| Buffers en la raíz | shared hit=2289 | la 1.ª shared hit=187 read=3; las otras shared hit=190 |

La mediana bajó 94.13% (17.04 veces). Los buffer hits de la raíz, ya en caché, bajaron de 2289 a 190 (91.70%).

La API hoy pide los partidos con `WHERE TournamentId = @id` y filtra `Round` en memoria. Ese predicado SQL ya tiene el índice de clave foránea `matches.TournamentId`. Un índice sobre `Round` no cambiaría el SQL actual. Índices que ya existen y cubren el código: `teams.Name` único, `groups (TournamentId, Name)` único, `matches` por `GroupId`, `HomeTeamId`, `TournamentId` y `VisitorTeamId`. No se creó ninguno nuevo sobre esas tablas.

Evidencia: `evidencias/logs/fase2-01-explain.txt`, `evidencias/sql/fase2-01-datos.sql`, `fase2-02-consulta.sql`, `fase2-03-indice.sql`, `evidencias/metricas/fase2-tiempos.txt`.

## Fase 3 — Metrics Server, HPA y carga (2026-11-18)

El nodo `kind` estaba otra vez `Exited`. Se arrancó con `podman start kind-control-plane`. Postgres y la API seguían `1/1`, con el mismo PVC. El clúster es Kubernetes 1.29.2, así que Metrics Server se instaló en **v0.7.2** (la v0.8.0 del README pide 1.31+). Se añadió `--kubelet-insecure-tls`, propio de kind de laboratorio.

Antes de la carga, `kubectl top` mostró la API en 10m de CPU (request 100m). El HPA del kit quedó aplicado: 1 a 3 réplicas, objetivo 40% de CPU.

La prueba duró 180 segundos, 64 workers, contra `GET /health` y `GET /tournaments` a través de `kubectl port-forward`. Resultado en `evidencias/metricas/fase3-carga.json`:

| Medida | Valor |
| :--- | :--- |
| Peticiones | 54896, todas con HTTP 200 |
| Errores | 0 |
| Throughput | 304.98 peticiones/s |
| Latencia min / p50 / p95 / p99 / max | 11.354 / 169.311 / 376.438 / 581.954 / 2371.427 ms |

El HPA sí escaló. Eventos de `kubectl describe hpa`:

- Nueva talla 2, porque el CPU superó el 40%. Esa lectura de 45% apareció en la espera previa al generador, con una sola réplica.
- Nueva talla 3, ya con el generador en marcha. El objetivo llegó a 259% y 264%. La condición `ScalingLimited` / `TooManyReplicas` impidió pasar de 3.

Durante la carga un Pod se quedó cerca del límite de 500m (pico 498m) y los otros dos recibieron poco tráfico. El port-forward entrega las conexiones a un solo Pod, así que el reparto entre réplicas no se vio. El promedio del HPA igual superó el 40% y se mantuvo en el máximo.

Al cerrar la prueba el CPU bajó a 1%. A las 18:29 seguían 3 réplicas: `ScaleDownStabilized`, la ventana de reducción todavía no había soltado la recomendación alta. Postgres llegó a 173m mientras se listaban torneos.

Capturas reales: `evidencias/imagenes/fase3-ui-health.png` (la página muestra `GET /health 200` y `Services running`) y `evidencias/imagenes/fase3-swagger.png`. No hay captura de Grafana: ese servicio no está en el clúster.

Evidencias: `evidencias/logs/fase3-01-start.txt`, `fase3-02-metrics.txt`, `fase3-03-load.txt`, `evidencias/metricas/fase3-carga.json`, `fase3-hpa-muestras.txt`.

## Fase 4 — Lo que el clúster no tiene (2026-11-18)

Comprobado en el clúster y en Fedora, salida en `evidencias/logs/fase4-00-check.txt`:

| Pieza | Resultado |
| :--- | :--- |
| Namespaces | `default`, `kube-node-lease`, `kube-public`, `kube-system`, `local-path-storage`, `tournaments` |
| Pods de ActiveMQ, consumer, Prometheus, Grafana, Tempo o Jenkins | Ninguno |
| Imagen del consumer o de ActiveMQ en Podman o en el nodo | Ninguna. En el nodo solo está `localhost/tournaments-api:dev` |
| Binario `jenkins` en Fedora | No está |

Los manifiestos `kubernetes/activemq.yml` y `kubernetes/consumer.yml` no se aplicaron. El consumer pide la imagen `localhost/tournaments-consumer:dev`, que este repositorio no construye, y el ConfigMap `app-config`. La API no publica ni consume mensajes. El `Jenkinsfile` y `.github/workflows/tests.yml` siguen siendo el pipeline de build y `dotnet test`; no hay un agente Jenkins en esta máquina para ejecutarlo.

Prometheus, Grafana y Tempo quedan sin desplegar: no hay un manifiesto compatible con esta API ni un endpoint de métricas de aplicación. Metrics Server y el HPA de la fase 3 son la telemetría que sí respondió.

## Grafana con la bajada medida (2026-11-18)

Grafana 11.4.0 quedó en el namespace `tournaments`, pod `1/1`. El manifiesto es `kindKitStarter/kubernetes/grafana.yml`. No lleva contraseña: el datasource apunta al Postgres que ya estaba y se creó en caliente. La conexión respondió `Database Connection OK`.

Se midió de nuevo la misma consulta sobre una tabla nueva, `lab.matches_rt` (300000 filas, 187 cumplen el filtro). Siete veces sin índice secundario y siete con `(tournament_id, round)`. Las tablas del Mundial no se modificaron. Mediana calculada por PostgreSQL: 13.070 ms sin índice y 0.754 ms con índice, una reducción de 94.2%.

El tablero `Tiempo de respuesta de la consulta` está en `http://127.0.0.1:3000/d/respuesta-indice`. Capturas:

- `evidencias/imagenes/fase3-grafana-bajada.png`: la serie cae de unos 19 ms a menos de 1 ms en cuanto se crea el índice, a las 18:36:50.
- `evidencias/imagenes/fase3-grafana-mediana.png`: el panel marca 94.2%.
- `evidencias/imagenes/fase3-grafana-barras.png`: 13.070 ms frente a 0.754 ms.

Los puntos están en `lab.response_samples` y el detalle en `evidencias/logs/fase3-grafana-measure.txt`.

