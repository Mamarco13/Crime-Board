# =============================================================================
# OpenCrime — Hito 3 · Entorno de laboratorio en AWS
# =============================================================================
# Orquesta los módulos de red, persistencia, secretos y cómputo. El backend
# remoto se configura en backend.tf + backend.hcl (S3 + DynamoDB).
# =============================================================================

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(
    var.tags,
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Hito        = "3"
      Owner       = "Mamarco13"
    }
  )
}

module "network" {
  source = "../../modules/network"

  name_prefix          = local.name_prefix
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  allowed_ingress_cidr = var.allowed_ingress_cidr
  app_ports            = var.app_ports
  tags                 = local.common_tags
}

module "storage" {
  source = "../../modules/storage"

  name_prefix       = local.name_prefix
  availability_zone = module.network.public_subnet_azs[0]
  size_gb           = var.data_volume_size_gb
  tags              = local.common_tags
}

module "secrets" {
  source = "../../modules/secrets"

  name_prefix = local.name_prefix
  tags        = local.common_tags
}

module "compute" {
  source = "../../modules/compute"

  name_prefix       = local.name_prefix
  aws_region        = var.aws_region
  instance_type     = var.instance_type
  subnet_id         = module.network.public_subnet_ids[0]
  security_group_id = module.network.app_security_group_id
  volume_id         = module.storage.volume_id
  device_name       = module.storage.device_name
  secret_arn        = module.secrets.secret_arn
  project_name      = var.project_name
  ghcr_image_tag    = var.ghcr_image_tag
  tags              = local.common_tags
}
