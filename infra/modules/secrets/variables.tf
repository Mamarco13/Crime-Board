variable "name_prefix" {
  description = "Prefijo del secreto."
  type        = string
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default     = {}
}
