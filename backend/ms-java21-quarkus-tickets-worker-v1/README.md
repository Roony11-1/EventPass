# ms-java21-quarkus-tickets-worker-v1

Worker reactivo independiente (`tickets-worker`). **Sin API HTTP, sin BD.**

Consume `orden.creada`, genera **1 `TicketEmitido` por unidad** (`codigo`=UUID) y publica `tickets.emitidos`.
**No persiste tickets**; la persistencia la hace `ms-java21-quarkus-tickets-v1` (`eventpass_tickets.tickets`)
consumiendo `tickets.emitidos`.

Estructura:
- `core/application/event` `OrdenCreadaEvent`, `TicketsEmitidosEvent`, `ITicketEmitidosPublisher`, `@RegisterForReflection`
- `core/application/usecase` `ProcesarOrdenCreadaUseCase`
- `core/domain` `OrdenCreadaProcesor`
- `infrastructure/messaging` `OrdenCreadaConsumer`, `TicketsEmitidosPublisher`

## Reactividad

- `@Incoming("ordenes-creadas")`, **sin `@Blocking`**; `CompletionStage<Void>` (Mutiny `Uni`, no bloquea).
- `procesor.procesar(...)` síncrono puro envuelto `Uni.createFrom().item(() -> ...)` (**lazy**, `Throwable`→`onFailure`); `transformToUni`.
- `MutinyEmitter<TicketsEmitidosEvent>.sendMessage(...)` → **`Uni<Void>`**; publicar no hace `subscribeAsCompletionStage`;
  use-case `transformToUni(p -> publisher.publicar(salida))`; consumer `subscribeAsCompletionStage`.
- `@Channel("tickets-emitidos")`; `auto-acknowledgement:false`.
- **`nack` explícito** si `procesar`/`publicar` falla; `ack` sólo si todo OK.
- **`nack`** en JSON inválido (`IOException|RuntimeException`) y **evento vacío `null`**.
- `Uni.createFrom().voidItem()`.
- `OrdenCreadaProcesor` valida `ordenId`, `eventoId>0`, `items`, `cantidad>0`, `tipoEntradaId>0`
  → fallo → `nack`; `ms-ticket-quarkus` no recibe evento inválido.

## Mensajería (RabbitMQ; `application.yml`)

`ordenes-creadas` ← `eventpass` topic `orden.creada`, cola `q.tickets.ordenes-creadas`.
`tickets-emitidos` → `eventpass` `tickets.emitidos`, `application/json`.
(Perfil `application-sqs.yml`; `quarkus-messaging-amazon-sqs`.) **No `MONGODB_*`.**
Variables `RABBITMQ_HOST/PORT/USERNAME/PASSWORD`, `WORKER_MANAGEMENT_PORT` (9000).
`quarkus.http.host-enabled=false`, `quarkus.management.enabled`, `quarkus-smallrye-health`, health `:9000/q/health`.

## Build / Docker

```bash
./mvnw quarkus:dev
./mvnw package && java -jar target/quarkus-app/quarkus-run.jar
```

- **`Dockerfile`**: JVM (`maven → temurin-21-jre`, `quarkus-app`), usado por `docker-compose.yml`. `EXPOSE 9000`.
- **`Dockerfile.native`**: **nativo** Mandrel (`ubi9-quarkus-mandrel-builder-image` → `ubi9-quarkus-micro-image`,
  `mvnw package -Dnative -DskipTests`, `*-runner`, `USER 1001`, `EXPOSE 9000`).
  **`docker compose` usa JVM; la imagen NATIVA se publica en GHCR**, no es la del compose.

## CI/CD (GHCR)

Publicado **nativo** por `.github/workflows/docker-publish.yml` (`publish-worker-native`,
imagen `eventpass-tickets-worker`), **al fusionar PR a `main`** (`pull_request closed` + `merged==true`),
**no al abrir PR**. **Verificación**: `Build native (verify, no push)` + **smoke `curl /q/health/live :9000`**;
**si falla, no se publica**. Tags `latest`+`sha-`. `packages:write`, `GITHUB_TOKEN`.
