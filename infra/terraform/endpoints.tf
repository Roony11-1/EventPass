# -----------------------------------------------------------------------------
# VPC endpoints.
#
# SQS es un servicio regional y vive fuera de la VPC. Los servicios ECS llegan a
# las colas por el endpoint de interfaz (sin salir por NAT). El endpoint de S3
# (gateway, sin costo) permite descargar capas de ECR sin NAT.
# -----------------------------------------------------------------------------

resource "aws_security_group" "sqs_endpoint" {
  name        = "${local.name_prefix}-sqs-endpoint"
  description = "HTTPS hacia el VPC endpoint de SQS"
  vpc_id      = aws_vpc.eventos.id
}

resource "aws_vpc_security_group_ingress_rule" "sqs_endpoint_from_ecs" {
  for_each = {
    auth    = aws_security_group.bff_auth.id
    ordenes = aws_security_group.ordenes.id
    tickets = aws_security_group.tickets.id
    eventos = aws_security_group.eventos.id
  }

  security_group_id            = aws_security_group.sqs_endpoint.id
  referenced_security_group_id = each.value

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS desde ${each.key}"
}

resource "aws_vpc_endpoint" "sqs" {
  vpc_id              = aws_vpc.eventos.id
  service_name        = "com.amazonaws.${var.aws_region}.sqs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.private[*].id
  security_group_ids  = [aws_security_group.sqs_endpoint.id]
  private_dns_enabled = true

  tags = {
    Name = "${local.name_prefix}-sqs-endpoint"
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.eventos.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = {
    Name = "${local.name_prefix}-s3-endpoint"
  }
}
