resource "aws_lb" "eventos" {
  name               = "${local.name_prefix}-eventos-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id
}

resource "aws_lb_target_group" "eventos" {
  name        = "${local.name_prefix}-eventos-tg"
  target_type = "ip"
  port        = local.eventos_container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.eventos.id

  health_check {
    enabled             = true
    path                = "/api/eventos"
    protocol            = "HTTP"
    matcher             = "200"
    healthy_threshold   = 2
    unhealthy_threshold = 5
    interval            = 30
    timeout             = 15
  }
}

resource "aws_lb_listener" "eventos" {
  load_balancer_arn = aws_lb.eventos.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.eventos.arn
  }
}

resource "aws_apigatewayv2_api" "eventos" {
  name          = "${local.name_prefix}-eventos"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_vpc_link" "eventos" {
  name               = "${local.name_prefix}-eventos"
  subnet_ids         = aws_subnet.public[*].id
  security_group_ids = [aws_security_group.vpc_link.id]
}

resource "aws_apigatewayv2_integration" "eventos" {
  api_id             = aws_apigatewayv2_api.eventos.id
  integration_type   = "HTTP_PROXY"
  integration_method = "ANY"
  integration_uri    = aws_lb_listener.eventos.arn
  connection_type    = "VPC_LINK"
  connection_id      = aws_apigatewayv2_vpc_link.eventos.id
}

resource "aws_apigatewayv2_route" "eventos" {
  api_id    = aws_apigatewayv2_api.eventos.id
  route_key = "ANY /api/eventos"
  target    = "integrations/${aws_apigatewayv2_integration.eventos.id}"
}

resource "aws_apigatewayv2_route" "eventos_proxy" {
  api_id    = aws_apigatewayv2_api.eventos.id
  route_key = "ANY /api/eventos/{proxy+}"
  target    = "integrations/${aws_apigatewayv2_integration.eventos.id}"
}

resource "aws_apigatewayv2_stage" "eventos" {
  api_id      = aws_apigatewayv2_api.eventos.id
  name        = "$default"
  auto_deploy = true
}
