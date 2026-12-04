import json
import os
import uuid
from datetime import datetime, timezone

import boto3

sqs = boto3.client("sqs")
OUT_QUEUE_URL = os.environ["OUT_QUEUE_URL"]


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
        sqs.send_message(QueueUrl=OUT_QUEUE_URL, MessageBody=json.dumps(salida))
        print(f"Orden {orden['ordenId']}: {len(tickets)} tickets emitidos")

    return {"procesados": len(event["Records"])}