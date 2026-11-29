output "vpc_id" {
  description = "ID de la VPC."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs de las subredes públicas."
  value       = aws_subnet.public[*].id
}

output "public_subnet_azs" {
  description = "Zonas de disponibilidad de las subredes públicas."
  value       = aws_subnet.public[*].availability_zone
}

output "private_subnet_ids" {
  description = "IDs de las subredes privadas."
  value       = aws_subnet.private[*].id
}

output "app_security_group_id" {
  description = "ID del grupo de seguridad de la aplicación."
  value       = aws_security_group.app.id
}

output "internet_gateway_id" {
  description = "ID del Internet Gateway."
  value       = aws_internet_gateway.this.id
}
