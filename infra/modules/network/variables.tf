variable "name_prefix" {
  description = "Prefijo común para nombrar los recursos de red."
  type        = string
}

variable "vpc_cidr" {
  description = "Rango CIDR de la VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Rangos CIDR de las subredes públicas (una por AZ, en orden)."
  type        = list(string)
  default     = ["10.42.10.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) >= 1
    error_message = "Debe existir al menos una subred pública."
  }
}

variable "private_subnet_cidrs" {
  description = "Rangos CIDR de las subredes privadas. Sin NAT para mantener el coste en cero."
  type        = list(string)
  default     = ["10.42.20.0/24", "10.42.21.0/24"]
}

variable "allowed_ingress_cidr" {
  description = "CIDR autorizado a acceder a los puertos de aplicación. Usa la IP pública del operador con /32."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_ingress_cidr, 0)) && var.allowed_ingress_cidr != "0.0.0.0/0"
    error_message = "allowed_ingress_cidr debe ser un CIDR válido y no puede ser 0.0.0.0/0."
  }
}

variable "app_ports" {
  description = "Puertos TCP de la aplicación expuestos al CIDR del operador."
  type        = list(number)
  default     = [8000, 8001, 8002, 8003, 8004]

  validation {
    condition     = alltrue([for port in var.app_ports : port > 0 && port <= 65535])
    error_message = "Cada puerto debe estar en el rango 1-65535."
  }
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default     = {}
}
