# =============================================================================
# OpenCrime — Hito 3 · Bootstrap del backend remoto
# =============================================================================
# Este módulo se ejecuta UNA vez por cuenta/región y usa estado local. Crea el
# bucket S3 cifrado y la tabla DynamoDB que después consume el backend remoto
# del entorno de laboratorio (`infra/environments/lab`).
#
# No debe contener secretos ni el estado de la aplicación.
# =============================================================================

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}
