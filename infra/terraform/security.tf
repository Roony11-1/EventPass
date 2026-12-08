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

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-eventos-alb"
  description = "ALB for eventos-service; inbound only from VPC Link"
  vpc_id      = aws_vpc.eventos.id

  ingress {
    description     = "HTTP from API Gateway VPC Link"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.vpc_link.id]
  }

}

resource "aws_vpc_security_group_egress_rule" "alb_to_eventos" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.eventos.id

  ip_protocol = "tcp"
  from_port   = 8080
  to_port     = 8080
  description = "HTTP to eventos-service"
}

resource "aws_security_group" "eventos" {
  name        = "${local.name_prefix}-eventos-service"
  description = "eventos-service Fargate"
  vpc_id      = aws_vpc.eventos.id

  ingress {
    description     = "HTTP from ALB"
    from_port       = local.eventos_container_port
    to_port         = local.eventos_container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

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
