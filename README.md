# EventPass

Monorepo de microservicios para gestión de eventos, órdenes y tickets
(JVY0101 - Evaluación Parcial N°2).

Todo el tráfico externo entra por el **gateway** (`:8080`); los servicios
hablan entre sí por la red interna de Docker.

## Servicios

| Servicio | Qué es / qué usa | Versión | JDK | Entorno | Base de datos |
|---|---|---|---|---|---|
| `gateway-service` | **Spring Cloud Gateway** (WebFlux); enruta `/api/**`, sin lógica de negocio. **Solo local:** en AWS lo reemplaza API Gateway | **Spring Boot 4.1.1** · **Spring Cloud** 2025.1.3 | 21 | solo local | sin BD |
| `ms-java21-springboot-ordenes-v1` | **Spring Boot** + Feign + AMQP/SQS; órdenes, reserva de aforo, eventos `orden.creada`/`tickets.emitidos` | **Spring Boot 4.1.1** | 21 | local · AWS | **MongoDB** `eventpass_ordenes` (local) · **MongoDB en EC2** (AWS) |
| `bff-auth-service` | **Spring Boot** BFF; registro/login, **JWT propio** (`JWT_SECRET`), `/api/auth` | **Spring Boot 4.1.1** · JWT 0.12.6 | 21 | local · AWS | **PostgreSQL** `eventpass_auth` (local) · **RDS PostgreSQL** (AWS) |
| `eventos-service` | **Spring Boot** + JPA; eventos, aforo, tipos de entrada, reserva | **Spring Boot 4.1.1** | 21 | local · AWS | **PostgreSQL** `eventpass_eventos` (local) · **RDS PostgreSQL** (AWS) |
| `ms-java21-quarkus-tickets-v1` | **Quarkus JVM** reactivo (`Uni`, Reactive Panache, Reactive Messaging); emite/persiste/valida tickets | Quarkus 3.40.1 | 21 | local · AWS | **MongoDB** `eventpass_tickets` (local) · **MongoDB en EC2** (AWS) |
| `ms-java21-quarkus-tickets-worker-v1` | **Quarkus NATIVO**; consumer `orden.creada` → publica `tickets.emitidos`; sin BD; en local/ECS health `:9000/q/health/live`, en AWS **Lambda nativa** (`provided.al2023`) | Quarkus 3.40.1 | **nativo** (binario; bytecode 21; builder **Mandrel 25**) | local · AWS | sin BD; **RabbitMQ local** · **SQS AWS** |

Mensajería: **RabbitMQ** `eventpass` en local; **Amazon SQS** en AWS
(`profile sqs` + `application-sqs.yml` para ECS; **`profile lambda`** para la
Lambda nativa del worker). El worker se empaqueta como **AWS Lambda nativa**
(`provided.al2023`, `quarkus-amazon-lambda`, handler `TicketsWorkerLambda`) con
`mvnw -Dnative -Dquarkus.profile=lambda`; en local (compose) usa su `Dockerfile`
JVM.

## Flujo principal

Una historia, en hitos. **Ana** es a la vez **cliente** (compradora) y **productora** (dueña del evento; roles del sistema `COMPRADOR`/`STAFF`, sin reescribir `bff-auth`). 

Ejemplo real: **Ana publica un evento**, **compra 3 entradas** para sí misma, el sistema **emite 3 tickets**, y luego **Ana va al evento y valida sus propios tickets** en la puerta. 

### Hito 0 - Ana se registra e inicia sesión
```http
POST /api/auth/registro            201 (409 si ya existe)
{ "nombre": "Ana", "email": "ana@test.com", "password": "123456", "rol": "COMPRADOR" }

POST /api/auth/login               -> token JWT
{ "email": "ana@test.com", "password": "123456" }
```

### Hito 1 - productora crea un evento con aforo
```http
POST /api/eventos                  -> evento con id
{
  "nombre": "Festival", "descripcion": "3 tickets", "fecha": "2026-12-20T20:00:00",
  "lugar": "Arena", "aforoTotal": 10, "tiposEntrada": [ { "nombre": "General", "precio": 15000 } ]
}
```
Reserva de aforo vía Feign a `eventos-service`. `@Valid` → **400**.

### Hito 2 - Ana (cliente) compra 3 entradas para sí misma
```http
POST /api/v1/ordenes               -> 202 (creada async); @Valid -> 400 INVALID_INPUT
{ "eventoId": 1, "compradorId": 1, "items": [ { "tipoEntradaId": 1, "cantidad": 3 } ] }
```
**ordenes-service** reserva aforo (Feign), persiste orden `CREADA`, y publica **`orden.creada`**
(routing `orden.creada`, cola `q.tickets.ordenes-creadas`, exchange `eventpass`, topic, durable; local RabbitMQ · nube SQS):

```json
{                                  // evento "orden.creada" (OrdenCreadaEvent)
  "ordenId": "665f...e1", "eventoId": 1, "compradorId": 1,
  "items": [ { "tipoEntradaId": 1, "cantidad": 3 } ],
  "createdAt": "2026-12-03T18:00:00Z"
}
```
`ordenId`, `eventoId`, `tipoEntradaId` se propagan; `eventoId>0`, `cantidad>0`, `tipoEntradaId>0`.

### Hito 3 — `tickets-worker` (nativo) procesa `orden.creada`
Único consumidor de `q.tickets.ordenes-creadas`. Valida el evento (no vacío; `ordenId`; `eventoId>0`; `items`; `cantidad>0`; `tipoEntradaId>0`),
genera **un ticket por unidad** (3 unidades → 3 tickets; `codigo` = UUID), `ack` sólo si todo OK; `nack` explícito en fallo o evento vacío.
Publica **un solo** `tickets.emitidos` (routing `tickets.emitidos`, cola `q.tickets.tickets-emitidos`):

```json
{                                  // evento "tickets.emitidos" (TicketsEmitidosEvent)
  "ordenId": "665f...e1", "eventoId": 1,
  "tickets": [
    { "codigo": "3f2a...", "tipoEntradaId": 1 },
    { "codigo": "9c1b...", "tipoEntradaId": 1 },
    { "codigo": "a7d4...", "tipoEntradaId": 1 }
  ],
  "emittedAt": "2026-12-03T18:00:01Z"
}
```

### Hito 4 — `tickets-service` persiste un ticket por unidad
**`ms-java21-quarkus-tickets-v1`** consume `tickets.emitidos`, valida (`codigo`, `ordenId`, `eventoId>0`, `tipoEntradaId>0`),
inserta en Mongo `eventpass_tickets.tickets`, `ack`/`nack`; `Uni` siempre suscrita, sin `@Blocking`. Índice único en `codigo`; `id=null`→insert.

```json
{                                  // documento tickets.tickets (TicketDocument)
  "_id": "...", "codigo": "3f2a...", "ordenId": "665f...e1",
  "eventoId": 1, "tipoEntradaId": 1, "estado": "EMITIDO", "createdAt": "2026-12-03T18:00:01Z"
}
```
Tickets API (`/api/v1/tickets`): **`GET /{id}`** sólo `_id` ObjectId (no cae a `codigo`); **`GET /por-codigo/{codigo}`**;
**`GET /por-orden/{ordenId}`**; **`POST /{codigo}/validar`**. Errores `TIC-400`/`TIC-404`/`TIC-409`/`TIC-422`.

### Hito 5 — ordenes marca la orden `EMITIDA`
ordenes-service escucha `tickets.emitidos` (`q.ordenes.tickets-emitidos` / `q.tickets.tickets-emitidos`); orden `CREADA` → **`EMITIDA`**.
`GET /api/v1/ordenes/{id}` (no `/por-orden`) → `"estado":"EMITIDA"`, `ticketIds`. **Ordenes**: `POST /api/v1/ordenes`→202; `@Valid`→400 `INVALID_INPUT`.

### Hito 6 - Ana va al evento y valida sus tickets
```http
POST /api/v1/tickets/{codigo}/validar     EMITIDO -> VALIDADO; 409 TIC-409 si re-valida; 404 TIC-404
```

## Requisitos

- Docker Desktop en ejecución
- Java 21 + Maven (solo si corres un servicio fuera de Docker)

## Puesta en marcha (local, 2 comandos)

```bash
cp .env.example .env
docker compose up --build
```

Levanta **todo en local** sin AWS; API en `http://localhost:8080`. Toda la configuración va por variables de entorno (`.env.example`); sin `.env` completo el compose falla.

## Probar

[`requests/e2e.http`](requests/e2e.http) (VS Code REST Client / Postman), **en orden** (`@name` obligatorio; variables encadenadas
`@eventoId`, `@tipoEntradaId`, `@ordenId`, `@ticketId1/2/3`, `@codigo1/2/3`, `@ordenTicketIds`, …; `@baseUrl=http://localhost:8080`).

Es un **test end-to-end (e2e) HTTP** contra el sistema levantado: recorre el flujo principal completo y **valida el estado real**:
1) registra y loguea; 2) crea evento; 3) crea orden (→202); 4) espera `tickets.emitidos`, obtiene los 3 tickets `por-orden`;
5) orden `EMITIDA`; 6) verifica ticket por `_id`, por `codigo`, `por-orden`; 7) **valida** los 3 tickets (`EMITIDO→VALIDADO`, `409` al re-validar, `404` inexistente).
Corre el archivo entero de arriba abajo; si `POST /api/v1/ordenes` da 400 o `ticketsPorOrden` devuelve `[]`, las variables quedan vacías.
Peticiones sueltas en `requests/*.http` (`auth`, `eventos`, `ordenes`, `tickets`). 

## Arquitectura · diagrama (alcance local + nube)

Un único diagrama, mismo comportamiento funcional; cambian **infraestructura** y **mensajería** (local RabbitMQ · nube SQS `profile sqs` + `application-sqs.yml`).

```mermaid
flowchart TB
  %% ============ ALCANCE LOCAL ============
  subgraph l_local["LOCAL · docker compose"]
    direction TB
    l_gw["gateway-service"] 
    l_gw --> l_ord["ordenes-service"]
    l_gw --> l_bff["bff-auth-service"]
    l_gw --> l_evt["eventos-service"]
    l_gw --> l_tk["tickets-service"]
    l_ord -. "reserva aforo" .-> l_evt
    l_ord <==>|"mensajería"| l_rabbit[("RabbitMQ")]
    l_rabbit <==>|"orden.creada"| l_worker["tickets-worker"]
    l_rabbit <==>|"tickets.emitidos"| l_tk
    l_rabbit <==>|"tickets.emitidos"| l_ord
    l_ord --- l_mongo[("MongoDB")]
    l_tk --- l_mongo
    l_bff --- l_pg1[("PostgreSQL")]
    l_evt --- l_pg2[("PostgreSQL")]
  end
  l_client(["Cliente"]) --> l_gw

  %% ============ NUBE AWS ============
  subgraph a_aws["NUBE · AWS"]
    direction TB
    a_apigw["API Gateway"]
    a_igw["Internet Gateway"]
    subgraph a_vpc["VPC"]
      direction TB
      subgraph a_pub["subred pública"]
        direction TB
        a_alb["ALB"]
        a_nat["NAT Gateway"]
      end
      subgraph a_priv["subred privada"]
        direction TB
        subgraph a_ecs["ECS Fargate cluster"]
          direction TB
          a_fargate["ordenes-service · tickets-service · bff-auth-service · eventos-service"]
        end
        a_doc[("MongoDB en EC2")]
        a_rds[("RDS PostgreSQL")]
        a_ep["VPC endpoint · SQS"]
      end
      a_alb --> a_fargate
      a_fargate --- a_doc
      a_fargate --- a_rds
      a_fargate <==>|"colas · via VPC endpoint"| a_ep
      a_pub -.-> a_igw
      a_priv -.->|"salida"| a_nat
    end
    a_apigw --> a_vlink["VPC Link"] --> a_alb
    a_sqs_in[("SQS · orden.creada")]
    a_sqs_tk[("SQS · tickets.emitidos · tickets")]
    a_sqs_ord[("SQS · tickets.emitidos · ordenes")]
    a_ep --> a_sqs_in
    a_sqs_tk --> a_ep
    a_sqs_ord --> a_ep
    a_sqs_in <==>|"consume"| a_lambda["AWS Lambda · tickets-worker (Quarkus nativo)"]
    a_lambda <==>|"emite"| a_sqs_tk
    a_lambda <==>|"emite"| a_sqs_ord
  end
  a_client(["Cliente"]) --> a_apigw
```

- **Local:** `docker compose up --build`, gateway, **RabbitMQ**, **Mongo local**, **Postgres local**; sin AWS.
- **Nube = AWS sí o sí:** API Gateway→VPC Link→ALB→**ECS Fargate**; **MongoDB en EC2**; **RDS**; VPC endpoints; imágenes `eventpass-*`. **VPC con `subred pública`** (NAT Gateway + acceso vía Internet Gateway; el **ALB es `internal`**, sólo alcanzable desde el VPC Link) y **`subred privada`** (ECS Fargate, EC2 MongoDB, RDS, VPC endpoints; sin acceso público directo; salida por NAT).
- **Enrutamiento cloud:** **no hay `gateway-service`**; API Gateway enruta cada `/api/*` directamente a su **listener interno del ALB**: `eventos` `:8082`, `auth` `:8081`, `ordenes` `:8083`, `tickets` `:8084`. (Cloud Map `eventpass.local` no está disponible en el Learner Lab.) Detalle en [`docs/ecs-arquitectura.md`](docs/ecs-arquitectura.md).
- **Amazon SQS es servicio regional gestionado: va FUERA de la VPC.** **El clúster ECS se comunica con las colas a través de VPC endpoints** (SQS). **Sin RabbitMQ en nube.** `profile sqs` + `application-sqs.yml`.
- **`tickets-worker` ES AWS Lambda NATIVA (Quarkus, runtime `provided.al2023`)** (no ECS, **fuera del clúster Fargate**, regional): **enchufado a SQS**; **consume** `orden.creada` (`SQS · orden.creada` / `q-tickets-ordenes-creadas`) y **emite** `tickets.emitidos` en **dos colas** (SQS no hace fanout): `q-tickets-tickets-emitidos` (tickets-service) y `q-ordenes-tickets-emitidos` (ordenes-service). En Lambda el polling lo hace el **event source mapping**, no el consumidor reactivo (`@Incoming`): el handler `TicketsWorkerLambda` (`profile lambda`) parsea el evento SQS y publica con `SqsClient`. `quarkus-amazon-lambda` + `quarkus-amazon-sqs`, IAM mínimo. En local sigue siendo contenedor RabbitMQ con fanout a `q.tickets.tickets-emitidos` y `q.ordenes.tickets-emitidos`; la CI sigue construyendo su imagen **Quarkus nativa** `eventpass-tickets-worker` (`Dockerfile.native`) para el modo ECS.
- **No implementado:** **Amazon Cognito** (fuera de alcance); **`bff-auth-service` sin cambios**. **No `terraform apply` aquí.**

## CI/CD · GitHub Actions + GHCR

Workflow [`Build & Push Backend to GHCR`](.github/workflows/docker-publish.yml). **La rama `main` no cambia.**

**Disparo:** `on.push.branches=[main]`. Corre **sólo cuando se actualiza `main`**, normalmente al fusionar un PR. `paths-ignore` (`docs/**`, `requests/**`, `**/*.md`, `**/*.drawio`, `**/*.html`): un cambio **sólo de documentación no relanza**. No corre al abrir/actualizar/cerrar PR; **no publica en PR**; `main` protegida **sólo PR**; el workflow **no** hace `git push`; `contents: read`. Convive con la protección de rama.

**Rebuild sólo lo que cambió (por servicio):** job `changes` + `dorny/paths-filter@v3` detecta qué rutas cambiaron; **sólo se reconstruye/publica el servicio cuyo `context` cambió**, o **todos** si cambia `infra` (`.github/workflows/docker-publish.yml`, `.gitattributes`). Un push relevante que no toca `backend/<svc>` **no** reconstruye ese servicio. `type=gha` cache evita recompilar capas sin cambios. (Sigue pidiendo confirmación en GitHub real.)

**Jobs independientes en paralelo (sin matriz estática, sin `fail-fast`):** un servicio que falla **no** bloquea a los demás. `needs: changes`. 

**Pipeline por servicio (sin saltarse nada):**
```text
checkout -> setup-buildx
  1) Build (verify, no push)   [push:false; linux/amd64]
  2) sólo si (1) OK -> login GHCR -> metadata -> Build & push  [push:true]
```
**Si la verificación correspondiente falla, ese servicio NO se publica.**

**Servicios / imágenes (GHCR `ghcr.io/<owner>`, tags `latest` + `sha-<sha>`, `linux/amd64`):**

| Job | Servicio | Dockerfile | Imagen |
|---|---|---|---|
| `publish-gateway` | gateway-service (**solo local**; AWS usa API Gateway) | `Dockerfile` | `eventpass-gateway-service` |
| `publish-ordenes` | ordenes `ms-java21-springboot-ordenes-v1` | `Dockerfile` | `eventpass-ordenes-service` |
| `publish-bff` | bff-auth-service | `Dockerfile` | `eventpass-bff-auth-service` |
| `publish-eventos` | eventos-service | `Dockerfile` | `eventpass-eventos-service` |
| `publish-tickets` | **tickets-service (JVM, NO nativo)** `ms-java21-quarkus-tickets-v1` | `Dockerfile` | `eventpass-tickets-service` |
| `publish-worker-native` | **tickets-worker NATIVO** `ms-java21-quarkus-tickets-worker-v1` | `Dockerfile.native` | `eventpass-tickets-worker` |

**Sólo `publish-worker-native` es nativo; `tickets-service` va JVM.**

- **Worker nativo:** builder `ubi9-quarkus-mandrel-builder-image:jdk-25` (Quarkus 3.40.1 nativo requiere **Mandrel 25**; bytecode Java 21); `mvnw package -Dnative -DskipTests`; runtime `ubi9-quarkus-micro-image`, `USER 1001`, `EXPOSE 9000`. **Verificación:** `Build native (verify, no push)`; si falla, **no se publica**. (Smoke test `/q/health/live` retirado por petición.)
- **Maven en Docker:** `mvnw`/`.mvn` (wrapper, LF, `+x`), `maven:3.9-eclipse-temurin-21`, `eclipse-temurin:21-jre-jammy`, **Java 21**; `dependency:go-offline`; `-B -ntp`, **sin `-q`**.
- **Permisos mínimos:** `contents: read`, `packages: write`, **`actions: write`**. GHCR `secrets.GITHUB_TOKEN`. **No** `contents: write`.
- **Caché BuildKit:** `cache-from: type=gha`, `cache-to: type=gha,mode=max`. `docker/setup-buildx-action@v3`.

```bash
echo "$GITHUB_TOKEN" | docker login ghcr.io -u <user> --password-stdin
docker pull ghcr.io/<owner>/eventpass-tickets-worker:latest
docker pull ghcr.io/<owner>/eventpass-tickets-service:latest
```

## Despliegue AWS con Terraform (ECS Fargate)

La arquitectura cloud completa ya está definida en `infra/terraform` y se aplica
de forma controlada con `infra/scripts/Deploy-Stack.ps1` (`init` → `fmt` →
`validate` → `plan` → `apply`). Provisiona:

- VPC/subredes/IGW/NAT, VPC Link, API Gateway (rutas por servicio), ALB interno.
- **ECS Fargate:** `eventos-service`, `bff-auth-service`, `ordenes-service`,
  `tickets-service`. **Sin `gateway-service`:** API Gateway hace el ruteo.
- **RDS PostgreSQL** para eventos y auth; **MongoDB 7 en EC2 (subred privada)**
  para ordenes y tickets (DocumentDB no permitido en Learner Lab; Cloud Map
  tampoco; se usan listeners internos del ALB).
- **SQS** (fuera de la VPC) + **VPC endpoints** (SQS y S3).
- **AWS Lambda `tickets-worker`** (Quarkus nativa, fuera de la VPC, enchufada a
  SQS `orden.creada`→`tickets.emitidos`).
- Secrets en **Secrets Manager** (password RDS auth, JWT, URIs de MongoDB).
- **IAM:** se reutiliza `LabRole` (el laboratorio no permite crear roles).

```powershell
.\infra\scripts\Deploy-Stack.ps1 -PlanOnly
.\infra\scripts\Deploy-Stack.ps1 -AutoApprove
```

El workflow `.github/workflows/docker-publish.yml` publica las imágenes
`eventpass-*` en GHCR al actualizar `main` (o manualmente con **Run workflow**).
**No hay workflow de deploy activo:** `terraform apply` se hace **a mano** desde
local (`Deploy-Stack.ps1`). `.github/workflows/deploy-aws.yml` se conserva como
material de aprendizaje marcado como **deprecated**, pero **no se ejecuta**
(era el legado de Swarm/EC2; los jobs tienen `if: false`).

- **No Amazon Cognito.** `bff-auth-service` mantiene su JWT propio.
- **No se hace `terraform apply` desde la CI:** el state sigue siendo local en
  `infra/terraform/terraform.tfstate` (Learner Lab).

## Ramas

`main` (estable, **sólo PR**) ← `dev` ← `feature/<servicio>`. Commits descriptivos
(`feat:`, `fix:`, `docs:`). **Docker publish a GHCR sólo al actualizar `main` (`on.push`; normalmente tras fusionar PR).**
