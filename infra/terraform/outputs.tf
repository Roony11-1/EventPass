output "eventos_service_name" {
  description = "Nombre del servicio ECS eventos-service"
  value       = aws_ecs_service.eventos_service.name
}

output "eventos_service_arn" {
  description = "ARN del servicio ECS eventos-service"
  value       = aws_ecs_service.eventos_service.id
}

output "eventos_task_definition_arn" {
  description = "ARN de la revisión actual del task definition"
  value       = aws_ecs_task_definition.eventos_service.arn
}

output "eventos_container_name" {
  description = "Nombre del contenedor dentro del task"
  value       = local.eventos_container_name
}

output "eventos_container_port" {
  description = "Puerto HTTP interno del contenedor"
  value       = local.eventos_container_port
}

output "eventos_log_group_name" {
  description = "CloudWatch Log Group del servicio"
  value       = aws_cloudwatch_log_group.eventos_service.name
}

output "api_gateway_url" {
  description = "URL base de API Gateway"
  value       = aws_apigatewayv2_stage.eventos.invoke_url
}

output "eventos_api_url" {
  description = "URL base de eventos-service por API Gateway + ALB"
  value       = "${trimsuffix(aws_apigatewayv2_stage.eventos.invoke_url, "/")}/api/eventos"
}

output "alb_dns_name" {
  description = "DNS interno del ALB (esquema internal), solo accesible desde el VPC Link"
  value       = aws_lb.eventos.dns_name
}

output "eventos_db_host" {
  description = "Endpoint RDS PostgreSQL eventos-service"
  value       = aws_db_instance.eventos.address
}

output "eventos_db_name" {
  description = "Base PostgreSQL eventos-service"
  value       = var.eventos_db_name
}

output "eventos_db_user" {
  description = "Usuario PostgreSQL eventos-service"
  value       = var.eventos_db_user
}

output "eventos_db_password_secret_arn" {
  description = "ARN del secret Secrets Manager con password RDS; no output de password"
  value       = aws_db_instance.eventos.master_user_secret[0].secret_arn
  sensitive   = true
}

output "vpc_id" {
  description = "VPC eventos-service"
  value       = aws_vpc.eventos.id
}

output "private_subnet_ids" {
  description = "Private subnets eventos-service + RDS"
  value       = aws_subnet.private[*].id
}

output "public_subnet_ids" {
  description = "Public subnets ALB + NAT + VPC Link"
  value       = aws_subnet.public[*].id
}

# ---------- SQS + tickets-worker ----------

output "sqs_ordenes_creadas_url" {
  description = "Cola que consume el tickets-worker (orden.creada)"
  value       = aws_sqs_queue.main["ordenes_creadas"].id
}

output "sqs_tickets_emitidos_url" {
  description = "Cola de tickets.emitidos para tickets-service"
  value       = aws_sqs_queue.main["tickets_emitidos"].id
}

output "sqs_ordenes_emitidos_url" {
  description = "Cola de tickets.emitidos para ordenes-service"
  value       = aws_sqs_queue.main["ordenes_emitidos"].id
}

output "tickets_worker_function_name" {
  description = "Nombre de la Lambda tickets-worker"
  value       = aws_lambda_function.tickets_worker.function_name
}

