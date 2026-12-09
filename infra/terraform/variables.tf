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

variable "bff_auth_image_uri" {
  description = "Imagen bff-auth-service"
  type        = string
}

variable "ordenes_image_uri" {
  description = "Imagen ordenes-service"
  type        = string
}

variable "tickets_image_uri" {
  description = "Imagen tickets-service (Quarkus JVM)"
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

# ---------- bff-auth-service ----------
variable "auth_db_name" {
  description = "Base PostgreSQL de bff-auth-service"
  type        = string
  default     = "eventpass_auth"
}

variable "auth_db_user" {
  description = "Usuario master de RDS para bff-auth-service"
  type        = string
  default     = "auth"
}

variable "jwt_secret" {
  description = "Clave usada por bff-auth-service para firmar JWT"
  type        = string
  sensitive   = true
}

variable "jwt_expiration_ms" {
  description = "Vigencia del JWT en milisegundos"
  type        = number
  default     = 3600000
}

# ---------- MongoDB en EC2 (ordenes + tickets) ----------
# NOTA Learner Lab: DocumentDB no esta permitido; MongoDB 7 en EC2 privada.
# Requiere `docdb_master_password` alfanumerico (no comillas), ver mongodb.tf.
variable "docdb_master_user" {
  description = "Usuario root de MongoDB"
  type        = string
  default     = "eventpass"
}

variable "docdb_master_password" {
  description = "Password root de MongoDB (definir en .env/tfvars; nunca commitear; alfanumerico)"
  type        = string
  sensitive   = true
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
