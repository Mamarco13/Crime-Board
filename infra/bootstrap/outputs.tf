output "state_bucket_name" {
  description = "Nombre del bucket S3 que almacena el estado remoto."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_arn" {
  description = "ARN del bucket S3 de estado."
  value       = aws_s3_bucket.state.arn
}

output "aws_region" {
  description = "Región del backend remoto."
  value       = var.aws_region
}

output "backend_config" {
  description = "Plantilla lista para copiar en infra/environments/lab/backend.hcl."
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.bucket}"
    key          = "hito3/lab/terraform.tfstate"
    region       = "${var.aws_region}"
    encrypt      = true
    use_lockfile = true
  EOT
}
