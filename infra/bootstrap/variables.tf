variable "aws_region" {
  description = "Región AWS donde se alojan el bucket de estado y la tabla de bloqueo."
  type        = string
  default     = "eu-west-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region debe tener el formato de una región AWS, por ejemplo eu-west-1."
  }
}

variable "project_name" {
  description = "Prefijo usado en los nombres de los recursos del backend."
  type        = string
  default     = "crime-board"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.project_name))
    error_message = "project_name solo admite minúsculas, números y guiones (3-30 caracteres)."
  }
}

variable "tags" {
  description = "Etiquetas adicionales aplicadas a todos los recursos del bootstrap."
  type        = map(string)
  default     = {}
}

variable "force_destroy_state_bucket" {
  description = "Permite vaciar el bucket de estado al destruir el bootstrap. Déjalo en false salvo en un laboratorio desechable."
  type        = bool
  default     = false
}
