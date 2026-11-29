output "volume_id" {
  description = "ID del volumen EBS de datos."
  value       = aws_ebs_volume.data.id
}

output "volume_arn" {
  description = "ARN del volumen EBS."
  value       = aws_ebs_volume.data.arn
}

output "availability_zone" {
  description = "Zona de disponibilidad del volumen."
  value       = aws_ebs_volume.data.availability_zone
}

output "device_name" {
  description = "Nombre de dispositivo solicitado para el adjunto."
  value       = var.device_name
}
