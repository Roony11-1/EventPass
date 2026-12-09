import json
import os
import uuid
from datetime import datetime, timezone

import boto3

sqs = boto3.client("sqs")

# SQS no hace fanout: el evento `tickets.emitidos` se publica en DOS colas,
# una por consumidor (tickets-service y ordenes-service).
OUT_TICKETS = os.environ.get("OUT_QUEUE_URL_TICKETS")
OUT_ORDENES = os.environ.get("OUT_QUEUE_URL_ORDENES")
LEGACY_OUT = os.environ.get("OUT_QUEUE_URL")

if OUT_TICKETS or OUT_ORDENES:
    OUT_QUEUES = [url for url in (OUT_TICKETS, OUT_ORDENES) if url]
else:
    # Compatibilidad con el despliegue manual anterior (una sola cola).
    OUT_QUEUES = [LEGACY_OUT] if LEGACY_OUT else []

if not OUT_QUEUES:
    raise RuntimeError(
        "Configura OUT_QUEUE_URL_TICKETS y OUT_QUEUE_URL_ORDENES "
        "(o OUT_QUEUE_URL como fallback)."
    )


def validar(orden):
    if not orden.get("ordenId"):
        raise ValueError("ordenId es obligatorio")
    if orden.get("eventoId", 0) <= 0:
        raise ValueError("eventoId debe ser > 0")
    if not orden.get("items"):
        raise ValueError("el evento debe traer al menos un item")
    for item in orden["items"]:
        if item.get("cantidad", 0) <= 0:
            raise ValueError("cantidad debe ser > 0")
        if item.get("tipoEntradaId", 0) <= 0:
            raise ValueError("tipoEntradaId debe ser > 0")


def lambda_handler(event, context):
    for record in event["Records"]:
        orden = json.loads(record["body"])
        validar(orden)

        tickets = []
        for item in orden["items"]:
            for _ in range(item["cantidad"]):
                tickets.append({
                    "codigo": str(uuid.uuid4()),
                    "tipoEntradaId": item["tipoEntradaId"],
                })

        salida = {
            "ordenId": orden["ordenId"],
            "eventoId": orden["eventoId"],
            "tickets": tickets,
            "emittedAt": datetime.now(timezone.utc).isoformat(),
        }
        body = json.dumps(salida)

        for queue_url in OUT_QUEUES:
            sqs.send_message(QueueUrl=queue_url, MessageBody=body)

        print(
            f"Orden {orden['ordenId']}: {len(tickets)} tickets emitidos "
            f"a {len(OUT_QUEUES)} cola(s)"
        )

    return {"procesados": len(event["Records"])}
