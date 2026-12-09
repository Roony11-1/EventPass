locals {
  tickets_service_name   = "tickets-service"
  tickets_container_name = "tickets-service"
  tickets_container_port = 8080
  tickets_log_group_name = "/ecs/${var.project}-${var.environment}/tickets-service"
}

resource "aws_cloudwatch_log_group" "tickets" {
  name              = local.tickets_log_group_name
  retention_in_days = 14
}

resource "aws_ecs_task_definition" "tickets" {
  family                   = local.tickets_service_name
  cpu                      = "512"
  memory                   = "1024"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]

  execution_role_arn = data.aws_iam_role.lab_role.arn
  task_role_arn      = data.aws_iam_role.lab_role.arn

  container_definitions = jsonencode([
    {
      name      = local.tickets_container_name
      image     = var.tickets_image_uri
      essential = true

      portMappings = [
        {
          containerPort = local.tickets_container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "SERVER_PORT"
          value = tostring(local.tickets_container_port)
        },
        {
          name  = "QUARKUS_PROFILE"
          value = "sqs"
        },
        {
          # Fargate + VPC endpoint SQS: el SDK async puede necesitar mas de
          # los 2s por defecto para adquirir una conexion. Si `GetQueueUrl`
          # falla transitoriamente, SmallRye memoiza ese fallo y deja de consumir.
          name  = "QUARKUS_SQS_ASYNC_CLIENT_CONNECTION_ACQUISITION_TIMEOUT"
          value = "30S"
        },
        {
          name  = "AWS_REGION"
          value = var.aws_region
        },
        {
          name  = "MONGODB_DATABASE"
          value = "eventpass_tickets"
        },
      ]

      secrets = [
        {
          name      = "MONGODB_URI"
          valueFrom = "${aws_secretsmanager_secret.mongodb_uris.arn}:TICKETS_MONGODB_URI::"
        },
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.tickets.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = local.tickets_service_name
        }
      }
    },
  ])
}

resource "aws_ecs_service" "tickets" {
  name            = local.tickets_service_name
  cluster         = aws_ecs_cluster.eventos.arn
  task_definition = aws_ecs_task_definition.tickets.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.tickets.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.tickets.arn
    container_name   = local.tickets_container_name
    container_port   = local.tickets_container_port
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
    aws_lb_listener.tickets,
  ]
}
