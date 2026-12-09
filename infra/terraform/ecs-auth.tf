locals {
  bff_auth_service_name   = "bff-auth-service"
  bff_auth_container_name = "bff-auth-service"
  bff_auth_container_port = 8081
  bff_auth_log_group_name = "/ecs/${var.project}-${var.environment}/bff-auth-service"
}

resource "aws_cloudwatch_log_group" "bff_auth" {
  name              = local.bff_auth_log_group_name
  retention_in_days = 14
}

resource "aws_ecs_task_definition" "bff_auth" {
  family                   = local.bff_auth_service_name
  cpu                      = "512"
  memory                   = "1024"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]

  execution_role_arn = data.aws_iam_role.lab_role.arn
  task_role_arn      = data.aws_iam_role.lab_role.arn

  container_definitions = jsonencode([
    {
      name      = local.bff_auth_container_name
      image     = var.bff_auth_image_uri
      essential = true

      portMappings = [
        {
          containerPort = local.bff_auth_container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "SERVER_PORT"
          value = tostring(local.bff_auth_container_port)
        },
        {
          name  = "DB_HOST"
          value = aws_db_instance.auth.address
        },
        {
          name  = "DB_PORT"
          value = "5432"
        },
        {
          name  = "DB_NAME"
          value = var.auth_db_name
        },
        {
          name  = "DB_USER"
          value = var.auth_db_user
        },
        {
          name  = "JWT_EXPIRATION_MS"
          value = tostring(var.jwt_expiration_ms)
        },
      ]

      secrets = [
        {
          name      = "DB_PASSWORD"
          valueFrom = "${aws_db_instance.auth.master_user_secret[0].secret_arn}:password::"
        },
        {
          name      = "JWT_SECRET"
          valueFrom = aws_secretsmanager_secret.jwt.arn
        },
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.bff_auth.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = local.bff_auth_service_name
        }
      }
    },
  ])
}

resource "aws_ecs_service" "bff_auth" {
  name            = local.bff_auth_service_name
  cluster         = aws_ecs_cluster.eventos.arn
  task_definition = aws_ecs_task_definition.bff_auth.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.bff_auth.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.auth.arn
    container_name   = local.bff_auth_container_name
    container_port   = local.bff_auth_container_port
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
    aws_db_instance.auth,
    aws_lb_listener.auth,
  ]
}
