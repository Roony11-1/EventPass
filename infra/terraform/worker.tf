# -----------------------------------------------------------------------------
# tickets-worker (AWS Lambda NATIVA de Quarkus, runtime provided.al2023, fuera de la VPC)
#
# Consume q-tickets-ordenes-creadas y publica el mismo `tickets.emitidos` en las
# dos colas de salida (tickets y ordenes). Ver sqs.tf.
#
# El zip nativo (target/function.zip del modulo Quarkus) se copia a
# infra/terraform/build/tickets-worker.zip antes del plan.
# Generacion: infra/scripts/Build-TicketsWorkerLambda.ps1
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "tickets_worker" {
  name              = "/aws/lambda/${local.name_prefix}-tickets-worker"
  retention_in_days = 14
}

resource "aws_lambda_function" "tickets_worker" {
  function_name = "${local.name_prefix}-tickets-worker"
  description   = "Quarkus native worker: orden.creada -> tickets.emitidos (2 colas)"

  role    = data.aws_iam_role.lab_role.arn
  runtime = "provided.al2023"
  # En runtime custom (provided.*) AWS ignora el handler: manda el evento al bootstrap.
  handler = "not.used.in.provided.runtime"

  architectures = ["x86_64"]

  timeout     = 60
  memory_size = 256

  filename         = "${path.module}/build/tickets-worker.zip"
  source_code_hash = filebase64sha256("${path.module}/build/tickets-worker.zip")

  environment {
    variables = {
      WORKER_OUT_TICKETS      = aws_sqs_queue.main["tickets_emitidos"].id
      WORKER_OUT_ORDENES      = aws_sqs_queue.main["ordenes_emitidos"].id
      DISABLE_SIGNAL_HANDLERS = "true"
    }
  }

  tags = {
    Service = "tickets-worker"
  }

  depends_on = [aws_cloudwatch_log_group.tickets_worker]
}

resource "aws_lambda_event_source_mapping" "tickets_worker_in" {
  event_source_arn = aws_sqs_queue.main["ordenes_creadas"].arn
  function_name    = aws_lambda_function.tickets_worker.arn

  batch_size = 1
  enabled    = true
}
