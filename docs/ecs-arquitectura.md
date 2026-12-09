# Arquitectura cloud de EventPass (AWS Learner Lab)

Esta guía explica **cómo está armado EventPass en AWS**, **por qué** se tomó cada
decisión y **cómo probarlo**. Está pensada para leerla de corrido, no como
referencia automática. Si buscás "qué hace tal archivo", cada sección apunta al
`.tf` correspondiente.

> **Importante:** el entorno es **AWS Academy Learner Lab**. Ese laboratorio
> bloquea varios permisos (crear roles IAM, Cloud Map, DocumentDB). La
> arquitectura que ves acá es la versión **funcional dentro de esas
> restricciones**. Donde el laboratorio obligó a tomar un atajo, lo marco con
> **“Learner Lab”** y explico cuál sería la alternativa “de producción”.

---

## 1. El mapa completo en una imagen

```text
                        Internet
                           │
                           ▼
              ┌──────────────────────────┐
              │   API Gateway (HTTP API) │   ← único punto de entrada público
              │   /api/eventos/**        │
              │   /api/auth/**           │
              │   /api/v1/ordenes/**     │
              │   /api/v1/tickets/**     │
              └────────────┬─────────────┘
                           │ VPC Link (ENI en subred pública)
                           ▼
              ┌──────────────────────────┐
              │  ALB interno (internal)  │   ← 4 listeners, uno por servicio
              │  :8082 eventos           │
              │  :8081 auth              │
              │  :8083 ordenes           │
              │  :8084 tickets           │
              └────────────┬─────────────┘
                           │ (subred privada)
     ┌──────────────┬──────┴───────┬──────────────┐
     ▼              ▼              ▼              ▼
┌─────────┐   ┌──────────┐   ┌───────────┐   ┌───────────┐
│ eventos │   │ bff-auth │   │  ordenes  │   │  tickets  │  ← ECS Fargate
│  :8080  │   │  :8081   │   │   :8080   │   │   :8080   │
└────┬────┘   └────┬─────┘   └─────┬─────┘   └─────┬─────┘
     │             │               │               │
     ▼             ▼               ▼               ▼
 RDS Postgres  RDS Postgres    MongoDB (EC2)   MongoDB (EC2)
 eventpass_    eventpass_      eventpass_      eventpass_
 eventos       auth            ordenes         tickets
                                  │               │
                                  └──────┬────────┘
                                         ▼
                              SQS (VPC endpoint)
                                         │
                                         ▼
                       Lambda tickets-worker (fuera de la VPC)
```

Leyenda rápida:

- **API Gateway** reemplaza al viejo `gateway-service` de Spring Cloud Gateway.
  Ya **no existe** un contenedor gateway: el ruteo por path lo hace AWS.
- **ALB interno**: un balanceador privado con **un listener por microservicio**.
  Cada listener apunta a su *target group*.
- **ECS Fargate**: 4 servicios (`eventos`, `auth`, `ordenes`, `tickets`).
- **MongoDB corre en una EC2** dentro de la subred privada (no DocumentDB).
- **SQS** conecta `ordenes` con la Lambda `tickets-worker` y esta con
  `tickets`/`ordenes`.

---

## 2. Por qué API Gateway y no `gateway-service`

El `gateway-service` original era un **Spring Cloud Gateway** cuyo único trabajo
era hacer *proxy pass-through*: recibía `/api/...` y lo reenviaba al servicio
correspondiente. No tenía lógica de negocio.

En AWS, **API Gateway HTTP API** hace exactamente eso, sin pagar una tarea
Fargate extra ni mantener una imagen más:

- Menos costo (una tarea Fargate menos).
- Menos superficie de error (un contenedor menos que puede crashear).
- El ruteo queda declarado en Terraform (`api-gateway.tf`), versionado y visible.

**Cuándo sí convendría tener un gateway propio:** si necesitaras filtros
complejos, rate limiting por usuario, reescritura de paths, agregación de
respuestas o autenticación custom que API Gateway no cubra. Para este proyecto,
API Gateway alcanza y sobra.

### 2.1 Rutas declaradas

En `api-gateway.tf` hay una integración `HTTP_PROXY` por servicio y dos rutas
por servicio (la ruta exacta y la jerárquica):

| Ruta | Integración (listener del ALB) |
| --- | --- |
| `ANY /api/eventos`, `ANY /api/eventos/{proxy+}` | `:8082` → `eventos-service` |
| `ANY /api/auth`, `ANY /api/auth/{proxy+}` | `:8081` → `bff-auth-service` |
| `ANY /api/v1/ordenes`, `ANY /api/v1/ordenes/{proxy+}` | `:8083` → `ordenes-service` |
| `ANY /api/v1/tickets`, `ANY /api/v1/tickets/{proxy+}` | `:8084` → `tickets-service` |

Todas salen por el mismo **VPC Link** y llegan al **ALB interno**. El ALB elige
el listener por **puerto**, y cada listener tiene un único *target group*.

> **Learner Lab:** la idea original era resolver servicios por **Cloud Map**
> (`eventos-service.eventpass.local`). El laboratorio deniega
> `servicediscovery:Create*`, así que usamos **listeners por puerto** en el ALB.
> Es una técnica válida también en producción cuando querés evitar DNS privado.

---

## 3. Los microservicios ECS

| Servicio | Imagen | Puerto contenedor | Persistencia / mensajería |
| --- | --- | --- | --- |
| `eventos-service` | `eventpass-eventos-service:latest` | 8080 | RDS PostgreSQL `eventpass_eventos` |
| `bff-auth-service` | `eventpass-bff-auth-service:latest` | 8081 | RDS PostgreSQL `eventpass_auth` + secret JWT |
| `ordenes-service` | `eventpass-ordenes-service:latest` | 8080 | MongoDB `eventpass_ordenes` + SQS |
| `tickets-service` | `eventpass-tickets-service:latest` | 8080 | MongoDB `eventpass_tickets` + SQS |

Archivos: `eventos-service.tf`, `ecs-auth.tf`, `ecs-ordenes.tf`,
`ecs-tickets.tf`.

Cada `aws_ecs_service` declara un bloque `load_balancer` que lo conecta a su
target group. El contenedor **no** se registra en Cloud Map; el ALB lo descubre
por el target group.

`tickets-worker` **no** es un servicio ECS: es una **Lambda nativa** (Quarkus,
runtime `provided.al2023`) definida en `worker.tf`, y vive **fuera** de la VPC.

### 3.1 Health checks

Cada target group tiene su health check apuntando a un endpoint del servicio:

- auth → `/api/auth/usuarios/1` (acepta `200-499`, porque un usuario inexistente
  devuelve 404 y eso igual demuestra que el servicio está vivo).
- ordenes → `/api/v1/ordenes/000000000000000000000000`
- tickets → `/api/v1/tickets/000000000000000000000000`

Aceptar `4xx` como sano es deliberado: el objetivo es saber que **la app
responde**, no que el recurso exista.

---

## 4. Persistencia: RDS + MongoDB en EC2

### 4.1 RDS PostgreSQL (eventos y auth)

Dos instancias `db.t3.micro`:

- `eventpass-dev-eventos` → base `eventpass_eventos`
- `eventpass-dev-auth` → base `eventpass_auth`

La contraseña la **genera y administra RDS** (`manage_master_user_password`). No
está en Terraform ni en el `.env`; ECS la lee desde Secrets Manager con
`valueFrom`. Ver `rds.tf`.

### 4.2 MongoDB en EC2 (**Learner Lab**)

`documentdb.tf` ya no existe. El laboratorio deniega la creación de instancias
DocumentDB (`rds:CreateDBInstance` con engine `docdb`), por lo que se usa:

- **1 instancia EC2 `t3.small`** en la **subred privada**, 30 GB gp3 cifrado.
- **MongoDB 7** instalado por `user_data` desde los tarballs oficiales
  (`fastdl.mongodb.org`), con `systemd` para que sobreviva reinicios.
- **Autenticación habilitada** (`--auth`) con usuario root definido por
  `TF_VAR_docdb_master_user` / `TF_VAR_docdb_master_password`.
- **Dos bases en el mismo proceso**: `eventpass_ordenes` y `eventpass_tickets`.
- Puerto `27017` abierto **solo** a los security groups de `ordenes` y
  `tickets`. Sin IP pública.

> **Por qué tarball y no `dnf`:** el repositorio `repo.mongodb.org` devolvía
> `404` intermitentes al descargar `repomd.xml` desde la VPC. El tarball de
> `fastdl.mongodb.org` respondió siempre `200`, así que el `user_data` es
> determinista. Si en el futuro el repo vuelve a funcionar, se puede cambiar.

Archivo: `mongodb.tf`.

Las cadenas de conexión se guardan en **Secrets Manager** (secret
`eventpass-dev-mongodb-uris`) como JSON:

```json
{
  "ORDENES_MONGODB_URI": "mongodb://eventpass:<pass>@<ip-privada>:27017/eventpass_ordenes?authSource=admin&retryWrites=false",
  "TICKETS_MONGODB_URI": "mongodb://eventpass:<pass>@<ip-privada>:27017/eventpass_tickets?authSource=admin&retryWrites=false"
}
```

> **`authSource=admin` es obligatorio.** El usuario se crea en la base
> `admin`, pero el driver usa por defecto la base de la URI
> (`eventpass_ordenes` / `eventpass_tickets`) para autenticarse. Sin
> `authSource=admin` el log de Mongo muestra
> `UserNotFound: Could not find user "eventpass" for db "eventpass_tickets"`
> y los servicios devuelven `500` en el health check.

> **Ojo con la contraseña:** se inyecta en el `user_data` y en `mongosh`, así que
> debe ser **alfanumérica** (sin `@`, `:`, `/`, comillas). Generala con:
> `-join ((48..57)+(65..90)+(97..122) | Get-Random -Count 32 | % {[char]$_})`

> **Producción:** lo correcto sería DocumentDB (o MongoDB Atlas) con TLS y
> réplica. Acá priorizamos que el laboratorio lo permita.

---

## 5. Red y seguridad

### 5.1 VPC

- `10.42.0.0/16` con 2 subredes públicas (ALB, NAT, VPC Link) y 2 privadas
  (ECS, RDS, MongoDB, endpoints).
- **NAT Gateway** para que la subred privada salga a internet (descargar imágenes
  de GHCR, por ejemplo).
- **VPC endpoints** (`endpoints.tf`): SQS (interfaz) y S3 (gateway). Así los
  servicios privados hablan con SQS sin salir por NAT y sin internet.

### 5.2 Security groups (modelo de “quién llama a quién”)

| SG | Entrada permitida |
| --- | --- |
| `vpc_link` | (sin entrada; solo salida) |
| `alb` | `:80` y `:8081-:8084` **solo** desde `vpc_link`; `:8082` también desde `ordenes` |
| `eventos` | `:8080` desde `alb` y desde `ordenes` |
| `bff_auth` | `:8081` desde `alb` |
| `ordenes` | `:8080` desde `alb` |
| `tickets` | `:8080` desde `alb` |
| `mongodb` | `:27017` desde `ordenes` y `tickets` |
| `postgres_*` | `:5432` desde su servicio |

Detalle en `security.tf`. La regla de oro: **ningún SG acepta `0.0.0.0/0` en
entrada**; solo se referencian otros security groups.

### 5.3 Secretos

`secrets.tf` crea:

- `eventpass-dev-jwt-secret` → `JWT_SECRET` de auth.
- `eventpass-dev-mongodb-uris` → URIs de Mongo (JSON de arriba).

Las task definitions los consumen con `secrets`/`valueFrom`, así que **no
aparecen** en la definición de la tarea ni en `docker inspect`.

> **IAM:** se reutiliza `LabRole` / `LabInstanceProfile` porque el laboratorio no
> permite crear roles nuevos. En producción cada servicio tendría su rol mínimo.

---

## 6. Mensajería asíncrona (SQS + Lambda)

```text
ordenes-service ──publica──▶ [orden.creada] ──▶ Lambda tickets-worker
                                                    │ emite tickets
                                                    ▼
                                             [tickets.emitidos]
                                              │            │
                                              ▼            ▼
                                        tickets-service  ordenes-service
```

- Colas en `sqs.tf`, con DLQ.
- La Lambda del worker está en `worker.tf`.
- Los servicios ECS leen/escriben SQS por el **VPC endpoint** (`endpoints.tf`).

---

## 7. Cómo desplegar

### 7.1 Requisitos

- Terraform ≥ 1.x y AWS CLI.
- Credenciales del **Learner Lab** en `.env` (AWS Academy → *AWS Details* →
  *Show* → copiar `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`,
  `AWS_SESSION_TOKEN`). **Caducan cada pocas horas**: si ves `ExpiredToken`,
  volvé a copiarlas.

### 7.2 Variables mínimas (`.env`)

```dotenv
TF_VAR_eventos_image_uri=ghcr.io/roony11-1/eventpass-eventos-service:latest
TF_VAR_ordenes_image_uri=ghcr.io/roony11-1/eventpass-ordenes-service:latest
TF_VAR_bff_auth_image_uri=ghcr.io/roony11-1/eventpass-bff-auth-service:latest
TF_VAR_tickets_image_uri=ghcr.io/roony11-1/eventpass-tickets-service:latest
TF_VAR_jwt_secret=<secreto-largo>
TF_VAR_docdb_master_user=eventpass
TF_VAR_docdb_master_password=<password-alfanumerico>
```

> Ya **no** existe `TF_VAR_gateway_image_uri`: el gateway se eliminó.

### 7.3 Plan y apply

```powershell
# solo plan
.\infra\scripts\Deploy-Stack.ps1 -PlanOnly

# apply sin preguntar
.\infra\scripts\Deploy-Stack.ps1 -AutoApprove
```

### 7.4 Verificar que quedó arriba

```powershell
# servicios ECS
aws ecs describe-services --cluster eventpass-dev-eventos `
  --services eventos-service bff-auth-service ordenes-service tickets-service `
  --query "services[].{name:serviceName,desired:desiredCount,running:runningCount,status:status}" `
  --output table

# salud de los 4 target groups
foreach ($tg in @('eventpass-dev-eventos-tg','eventpass-dev-auth-tg','eventpass-dev-ordenes-tg','eventpass-dev-tickets-tg')) {
  Write-Host "== $tg =="
  aws elbv2 describe-target-health --target-group-arn (aws elbv2 describe-target-groups --names $tg --query 'TargetGroups[0].TargetGroupArn' --output text) --query 'TargetHealthDescriptions[].TargetHealth.State' --output text
}
```

Esperá `healthy` en los 4. Si `ordenes`/`tickets` arrancaron antes de que
MongoDB terminara su `cloud-init`, el health check puede quedar `unhealthy`
unos minutos; se recupera solo o con un nuevo deployment:

```powershell
aws ecs update-service --cluster eventpass-dev-eventos --service ordenes-service --force-new-deployment
```

### 7.5 Outputs útiles

```powershell
terraform -chdir=infra/terraform output api_gateway_url
terraform -chdir=infra/terraform output mongodb_private_ip
terraform -chdir=infra/terraform output internal_service_urls
```

---

## 8. Cómo probarlo (`.http`)

Los archivos viven en [`requests/cloud/`](../requests/cloud/):

| Archivo | Qué prueba |
| --- | --- |
| `smoke.http` | que API Gateway responda |
| `auth.http` | registro, login, perfil |
| `eventos.http` | CRUD/listado de eventos |
| `ordenes.http` | crear orden (dispara SQS) |
| `tickets.http` | listar/validar tickets |
| `cloud-e2e.http` | flujo completo evento→orden→ticket |

1. Copiá la URL real:

   ```powershell
   $url = terraform -chdir=infra/terraform output -raw api_gateway_url
   ```

2. En VS Code (extensión *REST Client*) o JetBrains, editá
   `requests/cloud/http-client.env.json`:

   ```json
   {
     "cloud": {
       "baseUrl": "https://xxxxxxxxxx.execute-api.us-east-1.amazonaws.com"
     }
   }
   ```

   (sin `/` final; los `.http` agregan la ruta).

3. Elegí el entorno **cloud** y ejecutá las requests de arriba hacia abajo.
   Los `.http` guardan el token de login en variables para las siguientes
   llamadas.

También hay `requests/*.http` para probar contra **local** (`docker compose`).

---

## 9. Costos y apagado

Lo que más gasta en el laboratorio:

- **NAT Gateway** (por hora).
- **ALB** (por hora + LCU).
- **RDS** ×2 y **EC2 MongoDB**.
- **4 tareas Fargate**.

Apagar sin destruir (deja de facturar cómputo, no storage):

```powershell
aws ecs update-service --cluster eventpass-dev-eventos --service eventos-service --desired-count 0
aws ecs update-service --cluster eventpass-dev-eventos --service bff-auth-service --desired-count 0
aws ecs update-service --cluster eventpass-dev-eventos --service ordenes-service --desired-count 0
aws ecs update-service --cluster eventpass-dev-eventos --service tickets-service --desired-count 0

# MongoDB EC2
aws ec2 stop-instances --instance-ids (terraform -chdir=infra/terraform output -raw mongodb_instance_id)
```

> Si no existe el output `mongodb_instance_id`, obtenelo de
> `terraform -chdir=infra/terraform state show aws_instance.mongodb`.

`terraform destroy` requiere:

1. Poner `deletion_protection = false` en las dos RDS (`rds.tf`) y aplicar.
2. Vaciar/eliminar las colas SQS si tienen mensajes (o `force_destroy`).
3. Ejecutar `terraform destroy`.

---

## 10. Problemas típicos y solución

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| `ExpiredToken` | credenciales del lab caducadas | volver a copiar credenciales en `.env` |
| `AccessDenied` en `servicediscovery`/`docdb` | permiso bloqueado por el lab | ya se evita: sin Cloud Map ni DocumentDB |
| API Gateway devuelve `503` | target `unhealthy` | revisar logs ECS; esperar a Mongo |
| `ordenes`/`tickets` reinician en loop | Mongo aún no acepta conexiones | esperar `cloud-init`, forzar deployment |
| `ticketsPorOrden` viene `[]` + `SRMSG19302`/`SRMSG19400` | SQS no pudo resolver la cola por timeout de adquirir conexión (default `2S`) | `QUARKUS_SQS_ASYNC_CLIENT_CONNECTION_ACQUISITION_TIMEOUT=30S`, reaplicar `ecs-tickets`, revisar `SRMSG19304`, redrive DLQ |
| Todos los pasos de tickets dan `400` | `{{ticketId1}}` / `{{codigo1}}` quedaron sin resolver porque el paso `ticketsPorOrden` vino `[]` | corregir SQS; no reenviar pasos hasta que `ticketsPorOrden` traiga 3 items; reejecutar cloud-e2e en orden |
| health `500` + `UserNotFound` en Mongo | URI sin `authSource=admin` | agregar `?authSource=admin&retryWrites=false` |
| `mongodb.service` en `failed` | log creado por root, servicio corre como `mongod` | `chown -R mongod:mongod /var/log/mongodb /data/db` |
| `dnf` no encuentra `mongodb-org` | repo oficial devuelve `404` intermitente | instalar tarball de `fastdl.mongodb.org` |
| `InvalidPermission.Duplicate` | regla SG duplicada (inline + externa) | dejar **solo** reglas externas |
| Imagen no baja | sin salida a internet | revisar NAT / VPC endpoints |

Logs:

```powershell
aws logs tail /ecs/eventpass-dev/ordenes-service --follow
aws logs tail /ecs/eventpass-dev/tickets-service --follow
aws logs tail /ecs/eventpass-dev/eventos-service --follow
aws logs tail /ecs/eventpass-dev/bff-auth-service --follow
```

---

## 11. Diferencias con producción

| Tema | Learner Lab (hoy) | Producción sugerida |
| --- | --- | --- |
| Gateway | API Gateway HTTP API | API Gateway (+ WAF, authorizer, throttling) |
| Descubrimiento | listeners por puerto del ALB | Cloud Map o ECS Service Connect |
| Mongo | 1 EC2 con MongoDB 7 | DocumentDB o Atlas, TLS, réplica |
| IAM | `LabRole` compartido | un rol por tarea, mínimo privilegio |
| Secretos | Secrets Manager | Secrets Manager + rotación |
| TLS | HTTP interno | HTTPS extremo a extremo, ACM |
| Observabilidad | CloudWatch Logs | métricas, trazas (X-Ray/OTel), alarmas |
