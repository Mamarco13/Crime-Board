variable "name_prefix" {
  description = "Prefijo común para nombrar el volumen."
  type        = string
}

variable "availability_zone" {
  description = "Zona de disponibilidad del volumen (debe coincidir con la del host)."
  type        = string
}

variable "size_gb" {
  description = "Tamaño del volumen de datos en GiB."
  type        = number
  default     = 8

  validation {
    condition     = var.size_gb >= 1 && var.size_gb <= 100
    error_message = "size_gb debe estar entre 1 y 100 GiB para un laboratorio."
  }
}

variable "device_name" {
  description = "Nombre de dispositivo solicitado al adjuntar el volumen al host."
  type        = string
  default     = "/dev/sdf"
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default     = {}
}
