resource "aws_db_subnet_group" "eventos" {
  name       = "${local.name_prefix}-eventos"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "${local.name_prefix}-eventos"
  }
}

resource "aws_db_instance" "eventos" {
  identifier = "${local.name_prefix}-eventos"

  engine         = "postgres"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  db_name  = var.eventos_db_name
  username = var.eventos_db_user

  manage_master_user_password = true

  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = max(var.db_allocated_storage, 100)
  storage_type          = "gp3"
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.eventos.name
  vpc_security_group_ids = [aws_security_group.postgres_eventos.id]
  publicly_accessible    = false
  multi_az               = var.db_multi_az

  backup_retention_period   = var.db_backup_retention_period
  copy_tags_to_snapshot     = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.name_prefix}-eventos-final"
  deletion_protection       = true

  tags = {
    Name = "${local.name_prefix}-eventos"
  }
}

resource "aws_db_instance" "auth" {
  identifier = "${local.name_prefix}-auth"

  engine         = "postgres"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  db_name  = var.auth_db_name
  username = var.auth_db_user

  manage_master_user_password = true

  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = max(var.db_allocated_storage, 100)
  storage_type          = "gp3"
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.eventos.name
  vpc_security_group_ids = [aws_security_group.postgres_auth.id]
  publicly_accessible    = false
  multi_az               = var.db_multi_az

  backup_retention_period   = var.db_backup_retention_period
  copy_tags_to_snapshot     = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.name_prefix}-auth-final"
  deletion_protection       = true

  tags = {
    Name = "${local.name_prefix}-auth"
  }
}
