output "secret_arn" {
  description = "ARN del secreto de aplicación. Se pasa al rol de la instancia."
  value       = aws_secretsmanager_secret.app.arn
}

output "secret_name" {
  description = "Nombre del secreto."
  value       = aws_secretsmanager_secret.app.name
}

output "secret_version_id" {
  description = "Versión actual del secreto (útil para forzar refresco)."
  value       = aws_secretsmanager_secret_version.app.version_id
}
