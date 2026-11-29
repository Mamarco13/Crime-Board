# =============================================================================
# Capa de persistencia — volumen EBS cifrado para datos de la aplicación
# =============================================================================
# Se elige EBS gp3 (bloque) en lugar de RDS para el laboratorio:
#   - coste muy bajo y destrucción trivial,
#   - demuestra persistencia fuera del ciclo de vida del contenedor,
#   - misma AZ que la instancia (EBS es zonal).
# En una evolución a producción se sustituiría por RDS/ElastiCache con backups.
# =============================================================================

resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  size              = var.size_gb
  type              = "gp3"
  iops              = 3000
  throughput        = 125
  encrypted         = true

  tags = merge(var.tags, {
    Name      = "${var.name_prefix}-data"
    Purpose   = "opencrime-postgres-redis-data"
    DataClass = "lab"
  })
}
