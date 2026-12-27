variable "name_prefix" {
  description = "Prefijo común de los recursos del entorno."
  type        = string
}

variable "aws_region" {
  description = "Región AWS del laboratorio."
  type        = string
}

variable "github_repository" {
  description = "Repositorio autorizado en el formato propietario/nombre."
  type        = string
  default     = "Mamarco13/Crime-Board"
}

variable "github_branch" {
  description = "Única rama autorizada a asumir los roles mediante OIDC."
  type        = string
  default     = "main"
}

variable "github_owner_id" {
  description = "ID numérico inmutable del propietario en GitHub (aparece en el claim sub)."
  type        = string
  default     = ""
}

variable "github_repository_id" {
  description = "ID numérico inmutable del repositorio en GitHub (aparece en el claim sub)."
  type        = string
  default     = ""
}

variable "github_oidc_provider_arn" {
  description = "ARN de un proveedor OIDC de GitHub ya existente. Vacío para crear uno."
  type        = string
  default     = ""
}

variable "state_bucket_name" {
  description = "Bucket S3 que contiene el estado remoto de Terraform."
  type        = string
}

variable "state_key" {
  description = "Clave del objeto de estado remoto."
  type        = string
  default     = "hito3/lab/terraform.tfstate"
}

variable "instance_id" {
  description = "ID de la instancia EC2 que el rol de despliegue puede administrar por SSM."
  type        = string
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default     = {}
}
