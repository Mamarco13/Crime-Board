output "vpc_id" {
  description = "VPC del laboratorio."
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "Subredes públicas."
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Subredes privadas reservadas."
  value       = module.network.private_subnet_ids
}

output "app_security_group_id" {
  description = "Grupo de seguridad de la aplicación."
  value       = module.network.app_security_group_id
}

output "instance_id" {
  description = "ID de la instancia Docker."
  value       = module.compute.instance_id
}

output "instance_public_ip" {
  description = "IP pública del host (sin Elastic IP)."
  value       = module.compute.public_ip
}

output "instance_private_ip" {
  description = "IP privada del host."
  value       = module.compute.private_ip
}

output "instance_availability_zone" {
  description = "AZ del host."
  value       = module.compute.availability_zone
}

output "data_volume_id" {
  description = "Volumen EBS de datos cifrado."
  value       = module.storage.volume_id
}

output "secret_arn" {
  description = "Secreto de runtime en Secrets Manager."
  value       = module.secrets.secret_arn
}

output "secret_name" {
  description = "Nombre del secreto de runtime."
  value       = module.secrets.secret_name
}

output "iam_role_arn" {
  description = "Rol IAM del host."
  value       = module.compute.iam_role_arn
}

output "ssm_start_session_command" {
  description = "Acceso administrativo sin SSH."
  value       = module.compute.ssm_start_session_command
}

output "ssh_status" {
  description = "Mensaje explícito: SSH no está expuesto."
  value       = "SSH deshabilitado por diseño; usa SSM Session Manager."
}

output "github_audit_role_arn" {
  description = "Rol IAM de auditoría para GitHub Actions (vacío si OIDC no está activado)."
  value       = try(module.github_actions[0].audit_role_arn, "")
}

output "github_deploy_role_arn" {
  description = "Rol IAM de despliegue SSM para GitHub Actions (vacío si OIDC no está activado)."
  value       = try(module.github_actions[0].deploy_role_arn, "")
}

output "allowed_ingress_cidr" {
  description = "CIDR del operador con el que se aplicó el laboratorio; el CD lo lee del estado."
  value       = var.allowed_ingress_cidr
}
