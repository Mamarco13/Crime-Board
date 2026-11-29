# =============================================================================
# Capa de secretos — AWS Secrets Manager
# =============================================================================
# Las contraseñas se generan en el momento del apply y nunca se escriben en el
# repositorio. Se guardan como un único JSON para que el host las consuma con
# `aws secretsmanager get-secret-value` en el arranque.
#
# Nota de seguridad: el valor queda en el estado remoto de Terraform (cifrado
# en S3, con bloqueo y acceso restringido). En una organización real se usaría
# un KMS CMK, rotación automática y lectura directa desde el runtime.
# =============================================================================

resource "random_password" "postgres" {
  length  = 32
  special = false
}

resource "random_password" "redis" {
  length  = 32
  special = false
}

resource "random_password" "app_secret" {
  length  = 48
  special = false
}

resource "random_password" "jwt_secret" {
  length  = 48
  special = false
}

resource "random_password" "internal_api_key" {
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "app" {
  name                    = "${var.name_prefix}/app"
  description             = "Credenciales de runtime de OpenCrime (PostgreSQL, Redis, JWT e API interna)"
  recovery_window_in_days = 0

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-app-secret"
  })
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id

  secret_string = jsonencode({
    POSTGRES_USER     = "crimeboard"
    POSTGRES_DB       = "crimeboard"
    POSTGRES_PASSWORD = random_password.postgres.result
    REDIS_PASSWORD    = random_password.redis.result
    APP_SECRET_KEY    = random_password.app_secret.result
    JWT_SECRET_KEY    = random_password.jwt_secret.result
    INTERNAL_API_KEY  = random_password.internal_api_key.result
  })
}
