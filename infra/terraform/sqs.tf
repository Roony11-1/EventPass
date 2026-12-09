# -----------------------------------------------------------------------------
# SQS del flujo de tickets
#
# En RabbitMQ `tickets.emitidos` era un topic con fanout a DOS colas. SQS no
# tiene fanout: cada cola tiene un consumidor. Por eso el worker publica el
# mismo evento en dos colas distintas:
#
#   ordenes-service --[orden.creada]--> q-tickets-ordenes-creadas -> Lambda
#   Lambda --[tickets.emitidos]--> q-tickets-tickets-emitidos -> tickets-service
#   Lambda --[tickets.emitidos]--> q-ordenes-tickets-emitidos -> ordenes-service
#
# SQS no admite puntos en el nombre: se usan guiones (ver application-sqs.yml).
# -----------------------------------------------------------------------------

locals {
  sqs_queues = {
    ordenes_creadas  = "q-tickets-ordenes-creadas"
    tickets_emitidos = "q-tickets-tickets-emitidos"
    ordenes_emitidos = "q-ordenes-tickets-emitidos"
  }
}

# --- Dead letter queues -------------------------------------------------------
resource "aws_sqs_queue" "dlq" {
  for_each = local.sqs_queues

  name                      = "${each.value}-dlq"
  sqs_managed_sse_enabled   = true
  message_retention_seconds = 1209600 # 14 dias
}

# --- Colas principales --------------------------------------------------------
resource "aws_sqs_queue" "main" {
  for_each = local.sqs_queues

  name                       = each.value
  sqs_managed_sse_enabled    = true
  visibility_timeout_seconds = 60
  message_retention_seconds  = 345600 # 4 dias

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq[each.key].arn
    maxReceiveCount     = 3
  })

  tags = {
    Service = "tickets-messaging"
  }
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  for_each = local.sqs_queues

  queue_url = aws_sqs_queue.dlq[each.key].id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.main[each.key].arn]
  })
}
