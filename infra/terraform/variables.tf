variable "aws_region" {
  description = "Región AWS"
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Nombre del proyecto"
  type        = string
  default     = "eventpass"
}

variable "environment" {
  description = "Entorno, por ejemplo dev o prod"
  type        = string
  default     = "dev"
}

# ---------- eventos-service ----------
variable "eventos_image_uri" {
  description = "Imagen eventos-service, por ejemplo GHCR eventpass-eventos-service:latest"
  type        = string
}

variable "eventos_db_name" {
  type    = string
  default = "eventpass_eventos"
}

variable "eventos_db_user" {
  type    = string
  default = "eventos"
}

variable "desired_count" {
  type    = number
  default = 1
}

# ---------- Network ----------
variable "vpc_cidr" {
  type    = string
  default = "10.42.0.0/16"
}

# ---------- RDS PostgreSQL ----------
variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "db_allocated_storage" {
  type    = number
  default = 20
}

variable "db_engine_version" {
  type    = string
  default = "16"
}

variable "db_backup_retention_period" {
  type    = number
  default = 7
}

variable "db_multi_az" {
  type    = bool
  default = false
}
