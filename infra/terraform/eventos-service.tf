locals {
  eventos_service_name   = "eventos-service"
  eventos_container_name = "eventos-service"
  eventos_container_port = 8080
  eventos_log_group_name = "/ecs/${var.project}-${var.environment}/eventos-service"

  name_prefix = "${var.project}-${var.environment}"
}

resource "aws_cloudwatch_log_group" "eventos_service" {
  name              = local.eventos_log_group_name
  retention_in_days = 14
}

resource "aws_ecs_cluster" "eventos" {
  name = "${local.name_prefix}-eventos"
}

resource "aws_ecs_task_definition" "eventos_service" {
  family                   = local.eventos_service_name
  cpu                      = "512"
  memory                   = "1024"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]

  execution_role_arn = data.aws_iam_role.lab_role.arn
  task_role_arn      = data.aws_iam_role.lab_role.arn

  container_definitions = jsonencode([
    {
      name      = local.eventos_container_name
      image     = var.eventos_image_uri
      essential = true

      portMappings = [
        {
          containerPort = local.eventos_container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "SERVER_PORT"
          value = tostring(local.eventos_container_port)
        },
        {
          name  = "DB_HOST"
          value = aws_db_instance.eventos.address
        },
        {
          name  = "DB_PORT"
          value = "5432"
        },
        {
          name  = "DB_NAME"
          value = var.eventos_db_name
        },
        {
          name  = "DB_USER"
          value = var.eventos_db_user
        },
      ]

      secrets = [
        {
          name      = "DB_PASSWORD"
          valueFrom = "${aws_db_instance.eventos.master_user_secret[0].secret_arn}:password::"
        },
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.eventos_service.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = local.eventos_service_name
        }
      }
    },
  ])
}

resource "aws_ecs_service" "eventos_service" {
  name            = local.eventos_service_name
  cluster         = aws_ecs_cluster.eventos.arn
  task_definition = aws_ecs_task_definition.eventos_service.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.eventos.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.eventos.arn
    container_name   = local.eventos_container_name
    container_port   = local.eventos_container_port
  }

  health_check_grace_period_seconds = 120

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  wait_for_steady_state = true

  depends_on = [
    aws_lb_listener.eventos,
  ]
}
