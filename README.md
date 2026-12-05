# Tournament Services

Simulación del Mundial: grupos, todos contra todos con marcador inicial 0-0, tabla y eliminatoria hasta un campeón. La API es ASP.NET Core (.NET 10), EF Core y PostgreSQL 16. El esquema lo crean las migraciones de EF al arrancar. Los manifiestos que se aplican son los de `kindKitStarter/kubernetes/`.

## Correr en local

Hace falta .NET SDK 10 y Docker. Desde la raíz del repositorio:

```bash
docker compose up -d db
cd TournamentServices
dotnet tool restore
dotnet ef database update --project src/TournamentServices.Infrastructure --startup-project src/TournamentServices.Api
dotnet run --project src/TournamentServices.Api
```

La API queda en `http://localhost:8080`. La página de inicio es la simulación. `GET /health` responde `Services running`. `/swagger` lista el contrato. Si PostgreSQL ya está arriba, el proceso también aplica las migraciones pendientes al arrancar.

En la página, el orden es: Crear torneo, Crear grupos, Llenar grupos, Crear partidos, Simular grupos, Ver tabla, Jugar eliminatoria. La fase de grupos admite empates. La eliminatoria toma los dos primeros de cada grupo y sigue hasta que queda un campeón.

## Correr en kind

Estos comandos van en Fedora, con Bash, Podman y el clúster que ya se llama `kind`. El contexto es `kind-kind`. En esta máquina Fedora está en WSL (`FedoraLinux-44`) y `kubectl` 1.29.2 está en `~/.local/bin`. El clúster es Kubernetes 1.29.2. Hay que parar el Postgres de Docker Compose si también usa el puerto 5432 del host.

```bash
export PATH="$HOME/.local/bin:$PATH"
podman start kind-control-plane
kubectl get nodes
```

`Ready` en `kind-control-plane` confirma que el API del clúster responde. `dev`, `qa` y `prd` son otros clústeres de la misma máquina y este proyecto no los usa.

### Imagen

El `Containerfile` publica y corre la API con .NET 10. La política de la imagen es `Never`: kind solo usa la copia que se carga en el nodo.

```bash
podman build -f kindKitStarter/Containerfile \
  --ignorefile kindKitStarter/.containerignore \
  -t localhost/tournaments-api:dev .
podman save --format docker-archive -o /tmp/tournaments-api-dev.tar localhost/tournaments-api:dev
kind load image-archive /tmp/tournaments-api-dev.tar --name kind
rm /tmp/tournaments-api-dev.tar
```

Después de cambiar código, hay que repetir ese bloque y reiniciar el deployment:

```bash
kubectl -n tournaments rollout restart deployment/tournaments-api
kubectl -n tournaments rollout status deployment/tournaments-api --timeout=180s
```

### Base y API

```bash
kubectl create namespace tournaments --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f kindKitStarter/kubernetes/postgres.yml
kubectl apply -f kindKitStarter/kubernetes/app-config.yml
kubectl apply -f kindKitStarter/kubernetes/api.yml
kubectl -n tournaments rollout status statefulset/tournament-db --timeout=180s
kubectl -n tournaments rollout status deployment/tournaments-api --timeout=180s
```

Postgres 16 guarda los datos en el PVC `data-tournament-db-0`. La API escucha en `0.0.0.0:8080` porque `appsettings.json` trae `Urls=http://localhost:8080` y, dentro del Pod, el probe usa la IP del contenedor. Esa corrección está en el ConfigMap (`Urls` y `ASPNETCORE_URLS`).

En otra terminal:

```bash
kubectl -n tournaments port-forward service/tournaments-api 8080:8080
```

Abre `http://127.0.0.1:8080/`. Comprueba con:

```bash
curl -i http://127.0.0.1:8080/health
curl -i http://127.0.0.1:8080/teams
```

`/health` responde `Services running`. `/teams` responde `[]` si todavía no hay equipos, y además demuestra que la consulta a PostgreSQL funciona.

### Grafana

Grafana 11.4.0 lee los tiempos guardados en PostgreSQL. El acceso anónimo del laboratorio puede administrar el tablero. La contraseña de la base no está en el manifiesto: el script la toma del ConfigMap que ya está aplicado y crea el datasource.

```bash
kubectl apply -f kindKitStarter/kubernetes/grafana.yml
kubectl -n tournaments rollout status deployment/grafana --timeout=180s
kubectl -n tournaments port-forward service/grafana 3000:3000
```

En otra terminal, desde la raíz del repositorio:

```bash
bash evidencias/logs/fase3-grafana-configure.sh
```

El tablero queda en `http://127.0.0.1:3000/d/respuesta-indice`. Muestra la misma consulta siete veces sin índice secundario y siete veces con el índice `(tournament_id, round)`, sobre la tabla de laboratorio `lab.matches_rt`. Los datos viven en `lab.response_samples`. Grafana usa un volumen vacío: si el Pod se recrea, hay que volver a correr el script de configuración.

Para repetir la medición:

```bash
bash evidencias/logs/fase3-grafana-measure.sh
```

### Métricas y HPA

El clúster es 1.29, así que Metrics Server es la v0.7.2. El HPA del kit va de 1 a 3 réplicas cuando el CPU medio pasa del 40% del request (100m).

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml
kubectl -n kube-system patch deployment metrics-server --type=json \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s
kubectl top pods -n tournaments
kubectl apply -f kindKitStarter/kubernetes/api-hpa.yml
kubectl get hpa -n tournaments
```

`--kubelet-insecure-tls` es solo para este kind de laboratorio. `kubectl top` tiene que mostrar CPU antes de esperar que el HPA calcule un porcentaje.

## Pruebas

```bash
cd TournamentServices
dotnet test
```

Los tests de la API usan SQLite en un archivo temporal. El hook `scripts/pre-commit` corre `dotnet test` en cada commit. Si la API está en marcha, el build puede fallar porque el proceso tiene abiertos los DLL de `bin`. Hay que detenerla antes de commitear. En GitHub, `.github/workflows/tests.yml` vuelve a correr los tests en cada push.

## Baseline vs optimizado (reporte final)

El desglose para el reporte está en [`DESGLOSE_PROYECTO_FINAL.md`](DESGLOSE_PROYECTO_FINAL.md). Resumen:

- Índice compuesto `IX_matches_TournamentId_Round` (migración EF).
- `QueryOptimization:Enabled` (default `true`): filtro `Round` en SQL + `AddRange`; `false` = baseline.
- `kind.yml`: 1 control-plane + 2 workers; HPA hasta 4 réplicas.
- Scripts: `scripts/compare-baseline-optimized.sh`, `scripts/kind-multinode-load.sh`.

## Jenkins

El `Jenkinsfile` levanta la base con Docker Compose, compila, aplica `dotnet ef database update` contra `localhost:5432`, corre los tests y baja Compose. El agente necesita Docker, el SDK de .NET 10 y el puerto 5432 libre.

## Contrato

Los cuerpos son `application/json`. Los ids cumplen `^[A-Za-z0-9\-]+$`.

| Método | Ruta | Códigos |
| :--- | :--- | :--- |
| `GET` | `/health` | `200` |
| `GET/POST` | `/teams` | `200`, `201`, `400` |
| `GET/PUT/DELETE` | `/teams/{teamId}` | `200`, `204`, `400`, `404` |
| `GET/POST` | `/tournaments` | `200`, `201`, `400` |
| `GET/PUT/PATCH/DELETE` | `/tournaments/{tournamentId}` | `200`, `204`, `400`, `404` |
| `GET/POST` | `/tournaments/{tournamentId}/groups` | `200`, `201`, `400`, `404`, `422` |
| `POST` | `/tournaments/{tournamentId}/groups/generate` | `200`, `404` |
| `POST` | `/tournaments/{tournamentId}/groups/fill` | `200`, `404`, `422` |
| `GET/PUT/DELETE` | `/tournaments/{tournamentId}/groups/{groupId}` | `200`, `204`, `400`, `404` |
| `PATCH` | `/tournaments/{tournamentId}/groups/{groupId}/teams` | `204`, `400`, `404`, `422` |
| `GET/POST` | `/tournaments/{tournamentId}/matches` | `200`, `201`, `400`, `404`, `422` |
| `POST` | `/tournaments/{tournamentId}/matches/generate` | `200`, `404`, `422` |
| `POST` | `/tournaments/{tournamentId}/matches/simulate` | `200`, `404`, `422` |
| `GET` | `/tournaments/{tournamentId}/standings` | `200`, `404` |
| `POST` | `/tournaments/{tournamentId}/knockout` | `200`, `404`, `422` |
| `GET/DELETE` | `/tournaments/{tournamentId}/matches/{matchId}` | `200`, `204`, `400`, `404` |
| `PATCH` | `/tournaments/{tournamentId}/matches/{matchId}/score` | `200`, `400`, `404` |
