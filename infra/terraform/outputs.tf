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

# ---------- ECS: resto de servicios ----------

output "ecs_cluster_name" {
  description = "Cluster ECS compartido por todos los servicios"
  value       = aws_ecs_cluster.eventos.name
}

output "bff_auth_service_name" {
  description = "Nombre del servicio ECS bff-auth-service"
  value       = aws_ecs_service.bff_auth.name
}

output "ordenes_service_name" {
  description = "Nombre del servicio ECS ordenes-service"
  value       = aws_ecs_service.ordenes.name
}

output "tickets_service_name" {
  description = "Nombre del servicio ECS tickets-service"
  value       = aws_ecs_service.tickets.name
}

output "auth_api_url" {
  description = "URL de bff-auth-service por API Gateway"
  value       = "${trimsuffix(aws_apigatewayv2_stage.eventos.invoke_url, "/")}/api/auth"
}

output "ordenes_api_url" {
  description = "URL de ordenes-service por API Gateway"
  value       = "${trimsuffix(aws_apigatewayv2_stage.eventos.invoke_url, "/")}/api/v1/ordenes"
}

output "tickets_api_url" {
  description = "URL de tickets-service por API Gateway"
  value       = "${trimsuffix(aws_apigatewayv2_stage.eventos.invoke_url, "/")}/api/v1/tickets"
}

output "service_discovery_mode" {
  description = "Descubrimiento interno: listeners del ALB interno (Cloud Map no disponible en Learner Lab)"
  value       = "alb-listeners"
}

output "internal_service_urls" {
  description = "URLs internas por servicio (a traves del ALB interno)"
  value = {
    auth    = "http://${aws_lb.eventos.dns_name}:${local.internal_auth_port}"
    eventos = "http://${aws_lb.eventos.dns_name}:${local.internal_eventos_port}"
    ordenes = "http://${aws_lb.eventos.dns_name}:${local.internal_ordenes_port}"
    tickets = "http://${aws_lb.eventos.dns_name}:${local.internal_tickets_port}"
  }
}

# ---------- RDS auth ----------

output "auth_db_host" {
  description = "Endpoint RDS PostgreSQL de bff-auth-service"
  value       = aws_db_instance.auth.address
}

output "auth_db_name" {
  description = "Base PostgreSQL de bff-auth-service"
  value       = var.auth_db_name
}

output "auth_db_user" {
  description = "Usuario PostgreSQL de bff-auth-service"
  value       = var.auth_db_user
}

output "auth_db_password_secret_arn" {
  description = "ARN del secret Secrets Manager con password RDS de auth"
  value       = aws_db_instance.auth.master_user_secret[0].secret_arn
  sensitive   = true
}

# ---------- MongoDB (EC2) ----------

output "mongodb_instance_id" {
  description = "ID de la instancia EC2 con MongoDB"
  value       = aws_instance.mongodb.id
}

output "mongodb_private_ip" {
  description = "IP privada de la instancia EC2 con MongoDB"
  value       = aws_instance.mongodb.private_ip
}

output "mongodb_port" {
  description = "Puerto de MongoDB"
  value       = local.mongodb_port
}

output "mongodb_uris_secret_arn" {
  description = "ARN del secret con las URIs de MongoDB"
  value       = aws_secretsmanager_secret.mongodb_uris.arn
  sensitive   = true
}

output "jwt_secret_arn" {
  description = "ARN del secret con JWT_SECRET"
  value       = aws_secretsmanager_secret.jwt.arn
  sensitive   = true
}

