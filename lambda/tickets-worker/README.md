# Lambda `tickets-worker`

Función serverless (AWS Lambda, Python 3.12) que reemplaza al contenedor
`ms-java21-quarkus-tickets-worker-v1` en AWS.

## Qué hace

1. Se dispara cuando llega un mensaje a la cola SQS `q-tickets-ordenes-creadas`
   (lo publica el servicio de Órdenes al crear una orden).
2. Valida la orden (`ordenId`, `eventoId`, `items`, `cantidad`, `tipoEntradaId`).
3. Genera un ticket (UUID) por cada unidad de cada ítem.
4. Publica el resultado en la cola `q-tickets-tickets-emitidos`, que consumen
   Órdenes (pasa la orden a `EMITIDA`) y Tickets (guarda los tickets).

```
Órdenes → q-tickets-ordenes-creadas → Lambda → q-tickets-tickets-emitidos → Órdenes / Tickets
```

## Requisitos

- Dos colas SQS estándar: `q-tickets-ordenes-creadas` y `q-tickets-tickets-emitidos`
  (SQS no admite puntos en los nombres).
- Rol de ejecución con permisos de lectura y escritura en SQS (en el Learner Lab, `LabRole`).

## Despliegue

1. Lambda → **Crear función** → *Crear desde cero*: nombre `tickets-worker`,
   runtime **Python 3.12**, rol existente **LabRole**.
2. Pegar el contenido de `lambda_function.py` y pulsar **Deploy**.
3. En **Configuración → Variables de entorno** agregar:
   - `OUT_QUEUE_URL` = URL de la cola `q-tickets-tickets-emitidos`.
4. En **Agregar desencadenador** elegir **SQS** y la cola `q-tickets-ordenes-creadas`.

## Prueba

En SQS, cola `q-tickets-ordenes-creadas` → **Enviar mensaje** con este cuerpo:

```json
{"ordenId":"prueba-1","eventoId":1,"compradorId":1,"items":[{"tipoEntradaId":1,"cantidad":2}],"createdAt":"2026-12-03T23:00:00Z"}
```

Luego, en la cola `q-tickets-tickets-emitidos` → **Sondear mensajes**: debe aparecer un
mensaje con 2 tickets. Los registros de ejecución están en CloudWatch (Lambda → Monitor).