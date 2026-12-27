output "audit_role_arn" {
  description = "Rol de solo lectura usado por el job de auditoría Terraform."
  value       = aws_iam_role.audit.arn
}

output "deploy_role_arn" {
  description = "Rol restringido a SSM Run Command sobre la instancia del laboratorio."
  value       = aws_iam_role.deploy.arn
}

output "oidc_provider_arn" {
  description = "Proveedor OIDC de GitHub usado por los roles."
  value       = local.oidc_provider_arn
}
