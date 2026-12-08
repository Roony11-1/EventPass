variable "aws_region" {
  description = "Región AWS"
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Nombre del projecto"
  type        = string
  default     = "eventpass"
}

variable "environment" {
  description = "Entorno, por ejemplo dev o prod"
  type        = string
  default     = "dev"
}