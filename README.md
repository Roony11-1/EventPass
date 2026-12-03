# EventPass

Monorepo de microservicios para gestión de eventos, órdenes y tickets
(JVY0101 - Evaluación Parcial N°2).

Todo el tráfico externo entra por el **gateway** (`:8080`); los servicios
hablan entre sí por la red interna de Docker.

| Servicio | Stack | Dato | Puerto interno |
|---|---|---|---|
| `gateway-service` | Spring Cloud Gateway (WebFlux) | rutas | 8080 host |
| `ms-java21-springboot-ordenes-v1` | Spring Boot 4.1 + Feign + AMQP | MongoDB `eventpass_ordenes` | interno |
| `bff-auth-service` | Spring Boot 4.1 + JWT propio | Postgres `eventpass_auth` | interno |
| `eventos-service` | Spring Boot 4.1 + JPA | Postgres `eventpass_eventos` | interno |
| `ms-java21-quarkus-tickets-v1` | Quarkus 3.40 (JVM) + REST **reactivo** (`Uni`, Reactive Panache Mongo, Reactive Messaging) | MongoDB `eventpass_tickets` | interno |
| `ms-java21-quarkus-tickets-worker-v1` | Quarkus 3.40 + Reactive Messaging, **imagen nativa** (GraalVM/Mandrel) | **sin BD**; RabbitMQ | interno (`:9000` health) |

### Flujo principal

`POST /api/v1/ordenes` → reserva de aforo en eventos (Feign) →
`orden.creada` (RabbitMQ `eventpass`, routing `orden.creada`) →
**`tickets-worker`** (nativo, único consumidor de `q.tickets.ordenes-creadas`,
único que publica `tickets.emitidos`) →
**`tickets-service` (`ms-java21-quarkus-tickets-v1`)** reactivo consume
`tickets.emitidos` (`q.tickets.tickets-emitidos`, routing `tickets.emitidos`),
persiste **un ticket por unidad** en Mongo `eventpass_tickets.tickets`
(índice único en `codigo`, `id=null`→insert) y ack/nack →
ordenes-service marca orden `EMITIDA`.

- `ordenId`, `eventoId`, `tipoEntradaId` se propagan al evento.
- Worker valida `ordenId`, `eventoId>0`, `items`, `cantidad>0`, `tipoEntradaId>0`;
  `codigo` = `UUID`. `nack` explícito si `procesar`/`publicar` falla; `nack` en evento vacío.
- `tickets-service` valida `codigo`/`ordenId`, `eventoId>0`, `tipoEntradaId>0`;
  `Uni` siempre suscrita; sin `@Blocking`; `nack` en fallo.
- Tickets (`/api/v1/tickets`): **`GET /{id}`** sólo `_id` ObjectId (**no** cae a `codigo`);
  **`GET /por-codigo/{codigo}`** sólo `codigo`; **`GET /por-orden/{ordenId}`**; **`POST /{codigo}/validar`**.
  Errores `TIC-400`(inválido/no REST)/`TIC-404`/`TIC-409`/`TIC-422`.
- Ordenes: `POST /api/v1/ordenes` → **202**; **`GET /api/v1/ordenes/{id}`** (no `/por-orden`); `POST /api/v1/ordenes` `@Valid` → **400 `INVALID_INPUT`**.
- `POST /api/eventos` `@Valid` → **400**; eventos-service por Feign reserva aforo.

## Requisitos

- Docker Desktop en ejecución
- Java 21 + Maven (solo si corres un servicio fuera de Docker)

## Puesta en marcha (2 comandos)

```bash
cp .env.example .env
docker compose up --build
```

Eso levanta MongoDB + RabbitMQ + Postgres auth + Postgres eventos + los 6 servicios.
API en `http://localhost:8080`:

- `POST /api/auth/registro`, `POST /api/auth/login`
- `GET/POST /api/eventos`, `POST /api/eventos/{id}/reservar`
- `POST /api/v1/ordenes`, `GET /api/v1/ordenes/{id}`
- `GET /api/v1/tickets/{id}`, `GET /api/v1/tickets/por-codigo/{codigo}`,
  `GET /api/v1/tickets/por-orden/{ordenId}`, `POST /api/v1/tickets/{codigo}/validar`

En **compose**, `tickets-worker` se construye con `Dockerfile` **JVM**;
la publicación **nativa** es aparte (CI/GHCR), ver abajo. La imagen nativa
no cambia variables; management `:9000`.

## Probar

[`requests/e2e.http`](requests/e2e.http) (VS Code REST Client / Postman), **en orden**.
`@name` obligatorio (`registro`, `login`, `crearEvento`, `crearOrden`, `ticketsPorOrden`, `ordenEmitida`…).
Variables encadenadas: `@eventoId`, `@tipoEntradaId`, `@ordenId`, `@ticketId1/2/3`, `@ticketIds`,
`@codigo1/2/3`, `@ordenTicketIds`. Si `POST /api/v1/ordenes` da **400** o `ticketsPorOrden` devuelve `[]`,
esas variables quedan vacías. `POST /api/v1/ordenes`=**202**; `GET /api/v1/ordenes/{id}`.
Espera `tickets.emitidos`. Petición 9/14 `/por-codigo`; petición 15 `GET /api/v1/ordenes/{{ordenId}}`.

```text
@baseUrl = http://localhost:8080
```

## Tests y build por servicio

```bash
cd backend/ms-java21-springboot-ordenes-v1
EVENTOS_SERVICE_URL=http://localhost:8082 SPRING_MONGODB_URI=mongodb://localhost:27017/eventpass_ordenes ./mvnw test
cd backend/eventos-service && ./mvnw test
cd backend/gateway-service && ./mvnw test
cd backend/ms-java21-quarkus-tickets-v1 && ./mvnw test
cd backend/ms-java21-quarkus-tickets-worker-v1 && ./mvnw test
```

Toda la configuración va por variables de entorno (`.env.example`); sin `.env` completo el compose falla.
`ms-java21-quarkus-tickets-v1`: `SERVER_PORT`, `MONGODB_URI`, `MONGODB_DATABASE`, `RABBITMQ_*`.
`tickets-worker`: `RABBITMQ_*`, `WORKER_MANAGEMENT_PORT` (9000); **sin `MONGODB_*`**.

## Arquitectura · diagrama local vs nube

Diagrama: [`docs/DiagramaCloudFinal.drawio.html`](docs/DiagramaCloudFinal.drawio.html).
Explicación **local vs nube** + alcance: [`docs/arquitectura-local-vs-nube.md`](docs/arquitectura-local-vs-nube.md).

- **Local:** `docker compose up --build`, gateway `:8080`, RabbitMQ `eventpass`, Mongo `mongo:7`, Postgres; sin AWS.
- **Nube = AWS sí o sí** (diagrama): AWS API Gateway + VPC LINK + ALB + ECS Fargate + RDS + DocumentDB + Amazon SQS + VPC endpoints; mismo comportamiento funcional.
- **Nube requiere `application-sqs.yml` + `profile sqs`**: `QUARKUS_PROFILE=sqs` / `SPRING_PROFILES_ACTIVE=sqs`, `messaging.broker=sqs`, `smallrye-sqs`, `AWS_REGION`, `application-sqs.yml` (`-sqs`); `quarkus-messaging-amazon-sqs` añadido a `ms-ticket-quarkus`. (RabbitMQ sólo local.)
- **Terraform se usará** para implementar la arquitectura AWS del diagrama (IaC reproducible, `plan/apply`, state, VPC/subnets/IGW/NAT/VPC Link/API Gateway/ALB/ECS Fargate/RDS/DocumentDB/SQS/VPC endpoints/IAM; sin secretos; **no `terraform apply` aquí**; CI sólo build→GHCR). No se afirma AWS ya desplegado.
- **NO implementado:** **Amazon Cognito** (fuera de alcance); **`bff-auth-service` se queda tal cual está ahora** (JWT propio + Postgres `eventpass_auth`, `/api/auth`, `AUTH_SERVICE_URL`, sin cambios; sin Cognito).

## CI/CD · Docker publish (GHCR)

Workflow: [`.github/workflows/docker-publish.yml`](.github/workflows/docker-publish.yml)
(`Build & Push Backend to GHCR`, GHCR `ghcr.io/<owner>/...`, `packages: write`,
`GITHUB_TOKEN`, `permissions: contents: read`).

**Cuándo corre — PR fusionado a `main`, no al abrir PR:**

```yaml
on:
  pull_request:
    types: [closed]
    branches: [main]
if: github.event.pull_request.merged == true
```

- **No** se ejecuta al **hacer el PR** (`opened`, `synchronize`, `reopened`); corre al **fusionarlo** (`closed` + `merged`).
- `main` sigue **bloqueado a solo PR**; este workflow **no** publica en el PR, solo tras merge.
- No corre en `push` directo a `main` (salvo lo que añada `workflow_dispatch`; no incluido).

**Verificación + no publicar si falla (por carpeta/servicio):**

- `strategy.fail-fast: false`, cada servicio en su `context`/`dockerfile`, independiente.
- **Paso `Build (verify, no push)`** primero; **solo si tiene éxito** se login + **`push: true`**.
- **`docker/build-push-action` no publica nada si el build falla**; si **un servicio falla, ese servicio no se publica**, los demás sí.
- Tags `latest` + `sha-<sha>`, `platforms: linux/amd64`, `cache-from/to type=gha`.
- **Job `publish-jvm`** (5): `eventpass-gateway-service`, `eventpass-ordenes-service`,
  `eventpass-bff-auth-service`, `eventpass-eventos-service`, `eventpass-tickets-service`.

**Worker NATIVO (`publish-worker-native`):** `ms-java21-quarkus-tickets-worker-v1`
imagen **`eventpass-tickets-worker`** con **`Dockerfile.native`** (`Dockerfile` JVM sólo para compose).
Mandrel builder + `mvnw package -Dnative -DskipTests`, `quarkus-micro-image`, `EXPOSE 9000`, `USER 1001`.
**Verifica que funciona:** `Build native (verify, no push)` + **smoke test** `docker run` +
**`curl /q/health/live` en `:9000`** (`quarkus-smallrye-health`, `quarkus.management.enabled`,
**no** readiness contra Rabbit) → sólo entonces **`Build native and push`**. Si build/smoke falla, **no se publica**.
Mismo `if merged`. RabbitMQ no es necesario para el smoke.

**`Dockerfile`s usados:**
`gateway-service`, `ms-java21-springboot-ordenes-v1`, `bff-auth-service`, `eventos-service`,
`ms-java21-quarkus-tickets-v1`, `ms-java21-quarkus-tickets-worker-v1/Dockerfile[.native]`.

**Pull (ejemplo):**

```bash
echo "$GITHUB_TOKEN" | docker login ghcr.io -u <user> --password-stdin
docker pull ghcr.io/<owner>/eventpass-tickets-worker:latest
docker pull ghcr.io/<owner>/eventpass-tickets-service:latest
```

**Nota worker:** consumer `orden.creada` + publisher `tickets.emitidos`; **sin Mongo**;
`auto-acknowledgement:false`, `ack`/`nack`; `@RegisterForReflection`.
**`ms-ticket-quarkus`** sólo REST + consume `tickets.emitidos`; `buscarPorId`/`buscarPorCodigo` separados;
`TicketDocument` `@BsonId ObjectId id` + `@MongoEntity(collection="tickets")`.

## Ramas

`main` (estable, **sólo PR**) ← `dev` ← `feature/<servicio>`. Commits descriptivos
(`feat:`, `fix:`, `docs:`). **Docker publish a GHCR sólo al fusionar PR a `main`.**
