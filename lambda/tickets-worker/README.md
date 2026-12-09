# Lambda `tickets-worker` (LEGACY: ya no se despliega)

> **OBSOLETO.** El worker en AWS es ahora la **Lambda nativa de Quarkus**
> (`backend/ms-java21-quarkus-tickets-worker-v1`, perfil `lambda`, runtime
> `provided.al2023`). Este directorio queda solo como referencia historica del
> prototipo en Python; Terraform **no** lo usa.

Función serverless (AWS Lambda, Python 3.12) que reemplaza al contenedor
`ms-java21-quarkus-tickets-worker-v1` en AWS.

## Qué hace

1. Se dispara cuando llega un mensaje a la cola SQS `q-tickets-ordenes-creadas`
   (lo publica el servicio de Órdenes al crear una orden).
2. Valida la orden (`ordenId`, `eventoId`, `items`, `cantidad`, `tipoEntradaId`).
3. Genera un ticket (UUID) por cada unidad de cada ítem.
4. Publica **el mismo evento `tickets.emitidos` en dos colas** (SQS no hace
   fanout, a diferencia del topic de RabbitMQ en local):

```
Órdenes → q-tickets-ordenes-creadas → Lambda ─┬─> q-tickets-tickets-emitidos → tickets-service
                                              └─> q-ordenes-tickets-emitidos → ordenes-service
```

## Requisitos

Tres colas SQS estándar (SQS no admite puntos en el nombre):

| Cola | Productor | Consumidor |
| --- | --- | --- |
| `q-tickets-ordenes-creadas` | ordenes-service | Lambda `tickets-worker` |
| `q-tickets-tickets-emitidos` | Lambda | tickets-service |
| `q-ordenes-tickets-emitidos` | Lambda | ordenes-service |

Rol de ejecución con permisos de SQS (`LabRole` en el Learner Lab).

## Despliegue

Todo está en Terraform (`infra/terraform/sqs.tf` + `infra/terraform/worker.tf`):

```powershell
.\infra\scripts\Deploy-EventosService.ps1 -AutoApprove
```

El script empaqueta `lambda_function.py` en
`infra/terraform/build/tickets-worker.zip` antes del plan.

Variables de entorno que setea Terraform:

- `OUT_QUEUE_URL_TICKETS` = URL de `q-tickets-tickets-emitidos`
- `OUT_QUEUE_URL_ORDENES` = URL de `q-ordenes-tickets-emitidos`
- (`OUT_QUEUE_URL` queda sólo como fallback del despliegue manual anterior)

## Prueba

```powershell
pwsh -NoProfile -File .\local-docs\Test-SqsFlow.ps1
```

Envía un `orden.creada` de prueba, verifica que **ambas** colas reciban los
tickets y muestra el log de la Lambda (CloudWatch).
