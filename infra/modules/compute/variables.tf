variable "name_prefix" {
  description = "Prefijo común para nombrar los recursos de cómputo."
  type        = string
}

variable "aws_region" {
  description = "Región AWS del host."
  type        = string
}

variable "ami_id" {
  description = "AMI fijada para que terraform plan sea reproducible. Vacío usa la AMI AL2023 más reciente."
  type        = string
  default     = ""
}

variable "instance_type" {
  description = "Tipo de instancia EC2. t3.micro es elegible para la capa gratuita en muchas cuentas."
  type        = string
  default     = "t3.micro"
}

variable "subnet_id" {
  description = "Subred pública donde se lanza la instancia."
  type        = string
}

variable "security_group_id" {
  description = "Grupo de seguridad de la aplicación."
  type        = string
}

variable "volume_id" {
  description = "Volumen EBS de datos que se adjunta al host."
  type        = string
}

variable "device_name" {
  description = "Nombre de dispositivo solicitado para el volumen de datos."
  type        = string
  default     = "/dev/sdf"
}

variable "secret_arn" {
  description = "ARN del secreto con las credenciales de runtime."
  type        = string
}

variable "project_name" {
  description = "Nombre del proyecto, usado en el host y en las rutas."
  type        = string
  default     = "crime-board"
}

variable "repository_url" {
  description = "Repositorio público que se clona en el host para disponer de compose.yaml."
  type        = string
  default     = "https://github.com/Mamarco13/Crime-Board.git"
}

variable "ghcr_image_tag" {
  description = "Etiqueta inmutable de las imágenes de GHCR que se documenta en el .env del host."
  type        = string
  default     = "sha-eb9556e"
}

variable "root_volume_size_gb" {
  description = "Tamaño del disco raíz en GiB."
  type        = number
  default     = 8
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default     = {}
}
