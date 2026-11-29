output "instance_id" {
  description = "ID de la instancia EC2."
  value       = aws_instance.host.id
}

output "private_ip" {
  description = "IP privada del host."
  value       = aws_instance.host.private_ip
}

output "public_ip" {
  description = "IP pública del host (cambia si se detiene y arranca la instancia)."
  value       = aws_instance.host.public_ip
}

output "availability_zone" {
  description = "Zona de disponibilidad del host."
  value       = aws_instance.host.availability_zone
}

output "iam_role_arn" {
  description = "ARN del rol IAM del host."
  value       = aws_iam_role.host.arn
}

output "ssm_start_session_command" {
  description = "Comando para abrir una sesión administrativa sin SSH."
  value       = "aws ssm start-session --target ${aws_instance.host.id} --region ${var.aws_region}"
}
