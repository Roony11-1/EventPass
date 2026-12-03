# EventPass — diagrama: **local** vs **nube (AWS sí o sí)**

Diagrama de referencia (no se modifica): **[`docs/DiagramaCloudFinal.drawio.html`](DiagramaCloudFinal.drawio.html)**
(`DiagramaCloudFinal`, drawio export HTML; ábrelo en navegador o diagrams.net).

---

## Nube = **AWS sí o sí**

**En la nube se usará AWS sin excepción.** No es "puede ser otra cloud". El diagrama `DiagramaCloudFinal.drawio.html` **es arquitectura AWS**:
- **AWS Cloud → VPC → Private subnet**; **Amazon API Gateway → VPC LINK → ALB**; **ECS Fargate**; **Amazon DocumentDB with MongoDB compatibility**; **Amazon RDS**; **Amazon SQS**; **VPC Endpoint <<Interface>> (SQS)**; **NAT Gateway/Internet Gateway**; **public/private subnets**; `worker-tickets` (**AWS Lambda** en el dibujo; en **EventPass** el `tickets-worker` es contenedor **nativo** en Fargate, ver abajo).
- **Local** `docker-compose` **no es nube**; es sólo desarrollo. En **nube (AWS)** no se usan los contenedores `docker-compose` ni RabbitMQ `ordenes-rabbit` como infra final.

**CI/CD no iguala infra:** `.github/workflows/docker-publish.yml` **construye imágenes `eventpass-*` → GHCR** (`packages:write`, `GITHUB_TOKEN`, `linux/amd64`, worker **native** `Dockerfile.native` + smoke `/q/health/live`) al **fusionar PR a `main`**. **ECS Fargate consume esas imágenes** (GHCR con credenciales, o AWS ECR si Terraform lo monta; **no creamos ECR aquí**). **No ejecuta `terraform apply`.**

---

## Requiere los `application-sqs.yml` con `profile sqs`

**En nube AWS, la mensajería se activa con `smallrye-sqs` / Spring Cloud AWS SQS usando el `application-sqs.yml` + `sqs` profile.** No basta `application.yml` (RabbitMQ local). 

### `ms-java21-quarkus-tickets-v1` (`ms-ticket-quarkus`, `tickets-service`)
- Archivo **`src/main/resources/application-sqs.yml`** (**`application-sqs.yml`**, `-sqs`). 
- **Activar profile `sqs`:** `QUARKUS_PROFILE=sqs` (+ `QUARKUS_CONFIG_LOCATIONS` no necesario; `application-sqs.yml` en `src/main/resources`). 
- `quarkus.sqs.aws.region: ${AWS_REGION:us-east-1}`. 
- `mp.messaging.incoming.tickets-emitidos-in.connector: smallrye-sqs`, `queue: q.tickets.tickets-emitidos`, `failure-strategy: delete`. 
- Consumidor `@Incoming("tickets-emitidos-in")`, `Message<byte[]>`, **`ack`/`nack`**; con `smallrye-sqs`, `failure-strategy`. 
- **Dependencia** (**añadida** en `backend/ms-java21-quarkus-tickets-v1/pom.xml`): `io.quarkiverse.amazonservices:quarkus-messaging-amazon-sqs`, + `io.quarkiverse.amazonservices:quarkus-amazon-services-bom:3.23.0`. `quarkus-messaging-rabbitmq` sigue para local. 
- **No `@Blocking`.** `Uni`. `nack` explícito; `id=null`→insert; `ordenId` separado; **no** `buscarPorCodigo` en `buscarPorId`. 

### `ms-java21-quarkus-tickets-worker-v1` (`tickets-worker`, **nativo**)
- Archivo **`src/main/resources/application-sqs.yml`** (**`-sqs`**). 
- **`QUARKUS_PROFILE=sqs`.** `AWS_REGION`. 
- `ordenes-creadas.connector=smallrye-sqs`, queue `q.tickets.ordenes-creadas`, `failure-strategy=delete`. 
- `tickets-emitidos.connector=smallrye-sqs`, queue `q.tickets.tickets-emitidos`. 
- **Dependencia** `io.quarkiverse.amazonservices:quarkus-messaging-amazon-sqs`. `quarkus-messaging-rabbitmq` para local. **`application.yml` RabbitMQ ↔ `application-sqs.yml` SQS.** 
- `@Incoming`, `MutinyEmitter`, `Uni`, sin `@Blocking`, `ack/nack`, `nack` en evento vacío, **`ordenId` validado**. 

### `ms-java21-springboot-ordenes-v1` (`ordenes-service`, `ms-ordenes`)
- Archivo **`src/main/resources/application-sqs.yml`** (**`-sqs`**). 
- **`SPRING_PROFILES_ACTIVE=sqs`.** 
- `messaging.broker=sqs` (**`SqsOrdenEventPublisher`** `@ConditionalOnProperty sqs`, `SqsTicketsEmitidosListener`; `RabbitConfig`/`RabbitMq*` `rabbitmq` default excluidos). 
- `spring.autoconfigure.exclude: org.springframework.boot.amqp.autoconfigure.RabbitAutoConfiguration`. 
- `spring.cloud.aws.sqs.enabled=true`, `spring.cloud.aws.region.static=${AWS_REGION:us-east-1}`. 
- `q.tickets.ordenes-creadas`, `q.tickets.tickets-emitidos`, `q.ordenes.tickets-emitidos`, `orden.creada`/`tickets.emitidos`. **Spring Cloud AWS SQS** (`spring-cloud-aws` 4.x). 
- **Local** `messaging.broker=rabbitmq`, `application.yml`, `RabbitConfig`. 

**Credenciales AWS:** `AWS_REGION`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` **o mejor IAM role** en ECS; **no hardcodear**; **no** `sqs.endpoint` local salvo LocalStack (no incluido). **`AWS_*`/`SPRING_CLOUD_AWS_*`/`QUARKUS_SQS_*`.** 

**Coincidir nombres colas con Terraform.** `q.tickets.ordenes-creadas`, `q.tickets.tickets-emitidos`, `q.ordenes.tickets-emitidos`.

---

## Alcance / lo que **NO** se implementa

- **Amazon Cognito NO está dentro del alcance.** Diagrama `Amazon Cognito`, `VPC Endpoint <<Interface>> (Cognito)`, `bff→Cognito`. **No se implementa Cognito.** No `quarkus-oidc`, `spring-security-oauth2-resource-server`, `Cognito`, user-pool/issuer, `cognito-idp`, JWT verifier AWS, VPC endpoint Cognito real. 
- **`bff-auth-service` se queda tal cual está ahora.** `Spring Boot 4.1 + JWT propio`, `JwtUtil`, `/api/auth/registro`, `/api/auth/login`, `Usuario`, `Rol`, **Postgres `eventpass_auth`**, `JWT_SECRET`, `JWT_EXPIRATION_MS`, `AUTH_SERVICE_URL`, `gateway Path=/api/auth/**`. **Sin cambios por Cognito.** 
- **`ms-ticket...`, `ms-ticket-worker`, `ordenes`, `eventos`, `gateway` no se reescriben por este documento.** 
- **No se incluye LocalStack.** Local `docker-compose` no es nube; en nube AWS sí o sí con `sqs` + `application-sqs.yml`. 

---

## Terraform: se usará para implementar la arquitectura — **por qué**

**`Terraform`** (`HCL`, `terraform init/plan/apply/destroy`, **state**, módulos, `variables`, `outputs`, workspaces/envs `local`/`dev`/`prod`, `backend` remoto S3+DynamoDB lock, `provider` `hashicorp/aws`) **implementará la infraestructura AWS del diagrama `docs/DiagramaCloudFinal.drawio.html`.** 

**Este repo documenta que se usará Terraform; no se ejecuta `terraform apply` aquí.** `.github/workflows/docker-publish.yml` sólo build/push imágenes. 

**Qué provisionará (mismo comportamiento local→nube):**
- **VPC**, **public/private subnets**, route tables, **Internet Gateway**, **NAT Gateway**, **security groups**, **VPC Link**, **VPC Endpoint <<Interface>> SQS**. 
- **Amazon API Gateway** → `VPC LINK` → **ALB** → **ECS Fargate** (`bff-auth-service`, `eventos-service`, `ms-ordenes`, `ms-tickets`, `tickets-worker` nativo; task defs, IAM execution/task roles, logs CloudWatch, `AWS_REGION`; `messaging.broker=sqs`/`QUARKUS_PROFILE=sqs`/`SPRING_PROFILES_ACTIVE=sqs`, `application-sqs.yml`, imágenes `eventpass-*`). 
- **Amazon DocumentDB w/ MongoDB** (`eventpass_ordenes`, `eventpass_tickets`); **Amazon RDS PostgreSQL** (`eventpass_auth`, `eventpass_eventos`). 
- **Amazon SQS** colas `q.tickets.ordenes-creadas`, `q.tickets.tickets-emitidos`, `q.ordenes.tickets-emitidos`, DLQ; **VPC Endpoint SQS**; **sin RabbitMQ en nube** (local sí). 
- **IAM** mínimo (SQS send/receive/delete, no `*`); `secrets` (JWT, DB) vía `SSM`/`Secrets Manager`, **no** `.tfvars` con secretos. 
- **No `Amazon Cognito`.** No recursos Cognito. `bff-auth-service` igual. 

**Por qué Terraform:**
1. **Infraestructura como código (IaC):** reproducible, versionada en git, review en PR, no clickops; misma infra local→AWS→entornos. 
2. **`terraform plan` antes de `apply`; `apply` controlado; `destroy`; `drift`; rollback** (`state`); **`plan` en CI** (no `apply` aquí). 
3. **AWS sí o sí + SQS profile + diagrama:** crea API Gateway/VPC Link/ALB/Fargate/RDS/DocumentDB/SQS/VPC endpoints/IAM para que `application-sqs.yml` + `sqs` funcione. 
4. **Least privilege:** roles IAM ECS→SQS/DocumentDB/RDS; no credenciales hardcodeadas. 
5. **Sin Cognito:** `bff-auth-service` no cambia; no gastar recursos/alcance Cognito. 
6. **Separación app/infra:** `.github` publica imágenes; Terraform crea infra; ECS despliega. 

---

## Cómo se comporta **en local** (hoy)

`cp .env.example .env && docker compose up --build`, `docker-compose.yml`, `.env`. **Sin AWS.**
- **Spring Cloud Gateway `gateway-service` `:8080`** vs nube API Gateway+VPC Link+ALB. `ORDENES/AUTH/EVENTOS/TICKETS_SERVICE_URL`. base `http://localhost:8080`. 
- **6 contenedores** `eventpass-*` vs **ECS Fargate**. 
- `bff-auth-service`, `eventos-service`, `ms-ordenes`, `ms-tickets`, `tickets-service`, `tickets-worker`. 
- `bff` **JWT propio** + Postgres `eventpass_auth`. 
- **RabbitMQ `ordenes-rabbit` `eventpass`**, `orden.creada`, `tickets.emitidos`, `q.tickets.ordenes-creadas`, `q.tickets.tickets-emitidos`, `q.ordenes.tickets-emitidos`, `auto-acknowledgement=false`, `ack/nack` vs **Amazon SQS + `application-sqs.yml` `sqs`**. 
- **Mongo `mongo:7 ordenes-mongo`** `eventpass_ordenes`/`eventpass_tickets` vs **DocumentDB**; **Postgres local** vs **RDS**. 
- `tickets-worker` **nativo** vs diagrama `Lambda worker-tickets`; **`eventpass-tickets-worker` GHCR**, no Lambda, no `Dockerfile` JVM local compose (JVM) en prod nativo. 
- `requests/e2e.http` `@baseUrl=http://localhost:8080`. **Mismo contrato funcional**; en nube base=API Gateway. 

**Flujo (local hoy / nube con `sqs`):** `POST /api/v1/ordenes`→`orden.creada`→`q.tickets.ordenes-creadas`→`tickets-worker`→`tickets.emitidos`→`q.tickets.tickets-emitidos`→`tickets-service` reactivo inserta `eventpass_tickets.tickets`→`q.ordenes.tickets-emitidos`→`orden EMITIDA`; `GET /por-orden`; `POST /validar`. 

---

## Cómo se comporta **en la nube (AWS sí o sí + `sqs`)**

`docs/DiagramaCloudFinal.drawio.html` + Terraform. **API Gateway→VPC LINK→ALB→ECS Fargate private**; **SQS** (`sqs` profile + `application-sqs.yml`); **DocumentDB**; **RDS**; **VPC endpoints**; **NAT/IGW**; **IAM**. **`messaging.broker=sqs`; `QUARKUS_PROFILE=sqs`; `SPRING_PROFILES_ACTIVE=sqs`; `AWS_REGION`.** **RabbitMQ local no**. **`bff` igual. Cognito no.** **CI imágenes GHCR/ECS.** 

**Cognito (diagrama) NO se implementa.** **`bff-auth-service` sin cambios.** **Terraform crea AWS (no Cognito).** **`application-sqs.yml` `-sqs` + profile `sqs` obligatorio en nube.** 

---

## Conclusión

- **Referencia:** `docs/DiagramaCloudFinal.drawio.html`. 
- **Nube = AWS sí o sí.** 
- **Nube `sqs` profile + `application-sqs.yml` (`-sqs`) obligatorio** (`smallrye-sqs`, `smallrye`/`spring-cloud-aws`, `messaging.broker=sqs`, `AWS_REGION`, colas; **`quarkus-messaging-amazon-sqs`** añadido a `ms-ticket-quarkus`; **`spring-cloud-aws`** ordenes; worker ya lo tiene). 
- **`ms-java21-quarkus-tickets-worker-v1` nativo + SQS `application-sqs.yml`.** 
- **Terraform se usará para implementar la arquitectura AWS del diagrama**; razones arriba. 
- **`bff-auth-service` se queda tal cual está ahora.** 
- **Cognito NO está dentro del alcance** (no implementado; no Terraform Cognito; no `@Cognito`). 
- **CI `.github/workflows/docker-publish.yml` build→GHCR**, no `terraform apply`. 
