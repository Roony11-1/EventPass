# -----------------------------------------------------------------------------
# Secretos de aplicacion.
#
# - JWT de bff-auth-service.
# - URIs de MongoDB (MongoDB en EC2) para ordenes y tickets.
#
# Las task definitions inyectan estos valores con `secrets` y `valueFrom`, por
# lo que no quedan visibles en la definicion de la tarea.
# -----------------------------------------------------------------------------

resource "aws_secretsmanager_secret" "jwt" {
  name                    = "${local.name_prefix}-jwt-secret"
  description             = "JWT_SECRET de bff-auth-service"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "jwt" {
  secret_id     = aws_secretsmanager_secret.jwt.id
  secret_string = var.jwt_secret
}

resource "aws_secretsmanager_secret" "mongodb_uris" {
  name                    = "${local.name_prefix}-mongodb-uris"
  description             = "URIs de conexion a MongoDB para ordenes-service y tickets-service"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "mongodb_uris" {
  secret_id = aws_secretsmanager_secret.mongodb_uris.id

  secret_string = jsonencode({
    ORDENES_MONGODB_URI = local.ordenes_mongodb_uri
    TICKETS_MONGODB_URI = local.tickets_mongodb_uri
  })
}
