variable "aws_region" {
  description = "Región AWS del laboratorio."
  type        = string
  default     = "eu-west-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region debe tener el formato de una región AWS, por ejemplo eu-west-1."
  }
}

variable "project_name" {
  description = "Prefijo de los recursos."
  type        = string
  default     = "crime-board"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.project_name))
    error_message = "project_name solo admite minúsculas, números y guiones (3-24 caracteres)."
  }
}

variable "environment" {
  description = "Nombre del entorno lógico (se usa en nombres y etiquetas)."
  type        = string
  default     = "hito3-lab"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.environment))
    error_message = "environment solo admite minúsculas, números y guiones (3-20 caracteres)."
  }
}

variable "allowed_ingress_cidr" {
  description = "IP pública del operador en notación CIDR (/32). Nunca 0.0.0.0/0."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_ingress_cidr, 0)) && var.allowed_ingress_cidr != "0.0.0.0/0"
    error_message = "allowed_ingress_cidr debe ser un CIDR válido distinto de 0.0.0.0/0."
  }
}

variable "app_ports" {
  description = "Puertos TCP de aplicación expuestos únicamente al CIDR del operador."
  type        = list(number)
  default     = [8000, 8001, 8002, 8003, 8004]
}

variable "vpc_cidr" {
  description = "CIDR de la VPC del laboratorio."
  type        = string
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Subredes públicas. La primera aloja el host Docker."
  type        = list(string)
  default     = ["10.42.10.0/24"]
}

variable "private_subnet_cidrs" {
  description = "Subredes privadas reservadas para persistencia gestionada futura."
  type        = list(string)
  default     = ["10.42.20.0/24", "10.42.21.0/24"]
}

variable "ami_id" {
  description = "AMI fijada del laboratorio para que terraform plan sea reproducible entre ejecuciones."
  type        = string
  default     = "ami-01552ab9e4036d558"
}

variable "instance_type" {
  description = "Tipo de instancia EC2 del host de contenedores."
  type        = string
  default     = "t3.micro"
}

variable "data_volume_size_gb" {
  description = "Tamaño del volumen EBS de datos."
  type        = number
  default     = 8
}

variable "ghcr_image_tag" {
  description = "Etiqueta inmutable de las imágenes de GHCR usada en la verificación."
  type        = string
  default     = "sha-eb9556e"
}

variable "terraform_state_bucket" {
  description = "Bucket S3 del estado remoto. Si está vacío no se crean los roles OIDC de GitHub Actions."
  type        = string
  default     = ""
}

variable "terraform_state_key" {
  description = "Clave del objeto de estado remoto."
  type        = string
  default     = "hito3/lab/terraform.tfstate"
}

variable "github_repository" {
  description = "Repositorio de GitHub autorizado mediante OIDC (propietario/nombre)."
  type        = string
  default     = "Mamarco13/Crime-Board"
}

variable "github_branch" {
  description = "Rama autorizada a asumir los roles de GitHub Actions."
  type        = string
  default     = "main"
}

variable "github_owner_id" {
  description = "ID numérico inmutable del propietario de GitHub."
  type        = string
  default     = "123667656"
}

variable "github_repository_id" {
  description = "ID numérico inmutable del repositorio de GitHub."
  type        = string
  default     = "1420554255"
}

variable "github_oidc_provider_arn" {
  description = "ARN de un proveedor OIDC de GitHub existente. Vacío para crear uno."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Etiquetas adicionales para todos los recursos."
  type        = map(string)
  default     = {}
}
