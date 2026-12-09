locals {
  ordenes_service_name   = "ordenes-service"
  ordenes_container_name = "ordenes-service"
  ordenes_container_port = 8080
  ordenes_log_group_name = "/ecs/${var.project}-${var.environment}/ordenes-service"
}

resource "aws_cloudwatch_log_group" "ordenes" {
  name              = local.ordenes_log_group_name
  retention_in_days = 14
}

resource "aws_ecs_task_definition" "ordenes" {
  family                   = local.ordenes_service_name
  cpu                      = "512"
  memory                   = "1024"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]

  execution_role_arn = data.aws_iam_role.lab_role.arn
  task_role_arn      = data.aws_iam_role.lab_role.arn

  container_definitions = jsonencode([
    {
      name      = local.ordenes_container_name
      image     = var.ordenes_image_uri
      essential = true

      portMappings = [
        {
          containerPort = local.ordenes_container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "SERVER_PORT"
          value = tostring(local.ordenes_container_port)
        },
        {
          name  = "SPRING_PROFILES_ACTIVE"
          value = "sqs"
        },
        {
          name  = "AWS_REGION"
          value = var.aws_region
        },
        {
          name  = "EVENTOS_SERVICE_URL"
          value = "http://${local.alb_dns_name}:${local.internal_eventos_port}"
        },
      ]

      secrets = [
        {
          name      = "SPRING_DATA_MONGODB_URI"
          valueFrom = "${aws_secretsmanager_secret.mongodb_uris.arn}:ORDENES_MONGODB_URI::"
        },
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.ordenes.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = local.ordenes_service_name
        }
      }
    },
  ])
}

resource "aws_ecs_service" "ordenes" {
  name            = local.ordenes_service_name
  cluster         = aws_ecs_cluster.eventos.arn
  task_definition = aws_ecs_task_definition.ordenes.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ordenes.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.ordenes.arn
    container_name   = local.ordenes_container_name
    container_port   = local.ordenes_container_port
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
    aws_instance.mongodb,
    aws_lb_listener.ordenes,
  ]
}
