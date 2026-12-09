# ------------------------------ API Gateway VPC Link --------------------------

resource "aws_security_group" "vpc_link" {
  name        = "${local.name_prefix}-eventos-vpc-link"
  description = "API Gateway VPC Link for eventos-service"
  vpc_id      = aws_vpc.eventos.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ------------------------------- ALB interno ----------------------------------

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-eventos-alb"
  description = "ALB for eventos-service; inbound only from VPC Link"
  vpc_id      = aws_vpc.eventos.id
}

# ------------------------- ALB egress (salida del ALB hacia los targets) ----

# :80 -> eventos-service (compatibilidad)
resource "aws_vpc_security_group_egress_rule" "alb_to_eventos" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.eventos.id

  ip_protocol = "tcp"
  from_port   = local.eventos_container_port
  to_port     = local.eventos_container_port
  description = "HTTP to eventos-service"
}

# :8081 -> bff-auth-service
resource "aws_vpc_security_group_egress_rule" "alb_to_auth" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.bff_auth.id

  ip_protocol = "tcp"
  from_port   = local.bff_auth_container_port
  to_port     = local.bff_auth_container_port
  description = "HTTP to bff-auth-service"
}

# :8083 -> ordenes-service
resource "aws_vpc_security_group_egress_rule" "alb_to_ordenes" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.ordenes.id

  ip_protocol = "tcp"
  from_port   = local.ordenes_container_port
  to_port     = local.ordenes_container_port
  description = "HTTP to ordenes-service"
}

# :8084 -> tickets-service
resource "aws_vpc_security_group_egress_rule" "alb_to_tickets" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.tickets.id

  ip_protocol = "tcp"
  from_port   = local.tickets_container_port
  to_port     = local.tickets_container_port
  description = "HTTP to tickets-service"
}

# ------------------------- ALB ingress (entrada al ALB) ----------------------

# :80 desde el VPC Link de API Gateway
resource "aws_vpc_security_group_ingress_rule" "alb_http_from_vpc_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.vpc_link.id

  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80
  description = "HTTP from API Gateway VPC Link"
}

# :8081 desde el VPC Link - API Gateway -> bff-auth-service
resource "aws_vpc_security_group_ingress_rule" "alb_auth_from_vpc_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.vpc_link.id

  ip_protocol = "tcp"
  from_port   = local.internal_auth_port
  to_port     = local.internal_auth_port
  description = "HTTP to bff-auth-service from API Gateway"
}

# :8082 desde el VPC Link - API Gateway -> eventos-service
resource "aws_vpc_security_group_ingress_rule" "alb_eventos_from_vpc_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.vpc_link.id

  ip_protocol = "tcp"
  from_port   = local.internal_eventos_port
  to_port     = local.internal_eventos_port
  description = "HTTP to eventos-service from API Gateway"
}

# :8082 interno - ordenes -> eventos-service
resource "aws_vpc_security_group_ingress_rule" "alb_eventos_from_ordenes" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.ordenes.id

  ip_protocol = "tcp"
  from_port   = local.internal_eventos_port
  to_port     = local.internal_eventos_port
  description = "HTTP to eventos-service from ordenes-service"
}

# :8083 desde el VPC Link - API Gateway -> ordenes-service
resource "aws_vpc_security_group_ingress_rule" "alb_ordenes_from_vpc_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.vpc_link.id

  ip_protocol = "tcp"
  from_port   = local.internal_ordenes_port
  to_port     = local.internal_ordenes_port
  description = "HTTP to ordenes-service from API Gateway"
}

# :8084 desde el VPC Link - API Gateway -> tickets-service
resource "aws_vpc_security_group_ingress_rule" "alb_tickets_from_vpc_link" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.vpc_link.id

  ip_protocol = "tcp"
  from_port   = local.internal_tickets_port
  to_port     = local.internal_tickets_port
  description = "HTTP to tickets-service from API Gateway"
}

# ---------- eventos-service ----------

resource "aws_security_group" "eventos" {
  name        = "${local.name_prefix}-eventos-service"
  description = "eventos-service Fargate"
  vpc_id      = aws_vpc.eventos.id
}

resource "aws_vpc_security_group_ingress_rule" "eventos_from_alb" {
  security_group_id            = aws_security_group.eventos.id
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = local.eventos_container_port
  to_port     = local.eventos_container_port
  description = "HTTP from ALB"
}

resource "aws_vpc_security_group_ingress_rule" "eventos_from_ordenes" {
  security_group_id            = aws_security_group.eventos.id
  referenced_security_group_id = aws_security_group.ordenes.id

  ip_protocol = "tcp"
  from_port   = local.eventos_container_port
  to_port     = local.eventos_container_port
  description = "HTTP from ordenes-service"
}

resource "aws_vpc_security_group_egress_rule" "eventos_egress" {
  security_group_id = aws_security_group.eventos.id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
  description = "Allow all outbound"
}

# ---------- bff-auth-service ----------

resource "aws_security_group" "bff_auth" {
  name        = "${local.name_prefix}-bff-auth-service"
  description = "bff-auth-service Fargate"
  vpc_id      = aws_vpc.eventos.id
}

resource "aws_vpc_security_group_ingress_rule" "auth_from_alb" {
  security_group_id            = aws_security_group.bff_auth.id
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = local.bff_auth_container_port
  to_port     = local.bff_auth_container_port
  description = "HTTP from ALB"
}

resource "aws_vpc_security_group_egress_rule" "auth_egress" {
  security_group_id = aws_security_group.bff_auth.id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
  description = "Allow all outbound"
}

# ---------- ordenes-service ----------

resource "aws_security_group" "ordenes" {
  name        = "${local.name_prefix}-ordenes-service"
  description = "ordenes-service Fargate"
  vpc_id      = aws_vpc.eventos.id
}

resource "aws_vpc_security_group_ingress_rule" "ordenes_from_alb" {
  security_group_id            = aws_security_group.ordenes.id
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = local.ordenes_container_port
  to_port     = local.ordenes_container_port
  description = "HTTP from ALB"
}

resource "aws_vpc_security_group_egress_rule" "ordenes_egress" {
  security_group_id = aws_security_group.ordenes.id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
  description = "Allow all outbound"
}

# ---------- tickets-service ----------

resource "aws_security_group" "tickets" {
  name        = "${local.name_prefix}-tickets-service"
  description = "tickets-service Fargate"
  vpc_id      = aws_vpc.eventos.id
}

resource "aws_vpc_security_group_ingress_rule" "tickets_from_alb" {
  security_group_id            = aws_security_group.tickets.id
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = local.tickets_container_port
  to_port     = local.tickets_container_port
  description = "HTTP from ALB"
}

resource "aws_vpc_security_group_egress_rule" "tickets_egress" {
  security_group_id = aws_security_group.tickets.id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
  description = "Allow all outbound"
}

# ---------- RDS PostgreSQL ----------

resource "aws_security_group" "postgres_eventos" {
  name        = "${local.name_prefix}-eventos-postgres"
  description = "RDS PostgreSQL for eventos-service"
  vpc_id      = aws_vpc.eventos.id

  ingress {
    description     = "PostgreSQL from eventos-service"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.eventos.id]
  }
}

resource "aws_security_group" "postgres_auth" {
  name        = "${local.name_prefix}-auth-postgres"
  description = "RDS PostgreSQL for bff-auth-service"
  vpc_id      = aws_vpc.eventos.id

  ingress {
    description     = "PostgreSQL from bff-auth-service"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.bff_auth.id]
  }
}

# ---------- MongoDB (EC2) ----------
# Ver mongodb.tf: SG propio `mongodb`, inbound 27017 desde ordenes + tickets.
