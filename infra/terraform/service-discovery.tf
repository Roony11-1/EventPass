# -----------------------------------------------------------------------------
# Descubrimiento servicio-a-servicio dentro de la VPC.
#
# NOTA Learner Lab: el permiso `servicediscovery:CreatePrivateDnsNamespace`
# esta denegado, por lo que NO se usa AWS Cloud Map (`eventpass.local`).
# En su lugar, el ALB interno expone un listener HTTP por servicio:
#
#   :80    -> eventos-service   (compatibilidad; API Gateway enruta por puerto)
#   :8081  -> bff-auth-service
#   :8082  -> eventos-service
#   :8083  -> ordenes-service
#   :8084  -> tickets-service
#
# Los microservicios se llaman entre si por `http://<alb-dns>:<puerto>`.
# API Gateway tiene una ruta por microservicio hacia su listener.
# -----------------------------------------------------------------------------

locals {
  alb_dns_name = aws_lb.eventos.dns_name

  internal_auth_port    = 8081
  internal_eventos_port = 8082
  internal_ordenes_port = 8083
  internal_tickets_port = 8084
}

# ------------------------------ target groups ---------------------------------

resource "aws_lb_target_group" "auth" {
  name        = "${local.name_prefix}-auth-tg"
  target_type = "ip"
  port        = local.bff_auth_container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.eventos.id

  health_check {
    enabled             = true
    path                = "/api/auth/usuarios/1"
    protocol            = "HTTP"
    matcher             = "200-499"
    healthy_threshold   = 2
    unhealthy_threshold = 5
    interval            = 30
    timeout             = 15
  }
}

resource "aws_lb_target_group" "ordenes" {
  name        = "${local.name_prefix}-ordenes-tg"
  target_type = "ip"
  port        = local.ordenes_container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.eventos.id

  health_check {
    enabled             = true
    path                = "/api/v1/ordenes/000000000000000000000000"
    protocol            = "HTTP"
    matcher             = "200-499"
    healthy_threshold   = 2
    unhealthy_threshold = 5
    interval            = 30
    timeout             = 15
  }
}

resource "aws_lb_target_group" "tickets" {
  name        = "${local.name_prefix}-tickets-tg"
  target_type = "ip"
  port        = local.tickets_container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.eventos.id

  health_check {
    enabled             = true
    path                = "/api/v1/tickets/000000000000000000000000"
    protocol            = "HTTP"
    matcher             = "200-499"
    healthy_threshold   = 2
    unhealthy_threshold = 5
    interval            = 30
    timeout             = 15
  }
}

# ------------------------------- listeners ------------------------------------

resource "aws_lb_listener" "auth" {
  load_balancer_arn = aws_lb.eventos.arn
  port              = local.internal_auth_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.auth.arn
  }
}

resource "aws_lb_listener" "eventos_service" {
  load_balancer_arn = aws_lb.eventos.arn
  port              = local.internal_eventos_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.eventos.arn
  }
}

resource "aws_lb_listener" "ordenes" {
  load_balancer_arn = aws_lb.eventos.arn
  port              = local.internal_ordenes_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.ordenes.arn
  }
}

resource "aws_lb_listener" "tickets" {
  load_balancer_arn = aws_lb.eventos.arn
  port              = local.internal_tickets_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tickets.arn
  }
}
