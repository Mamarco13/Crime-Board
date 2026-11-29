# =============================================================================
# Capa de red — VPC, subredes, enrutamiento y grupo de seguridad
# =============================================================================
# Topología mínima de laboratorio:
#   - 1 subred pública con Internet Gateway para el host de contenedores.
#   - 2 subredes privadas sin NAT (coste cero) reservadas para persistencia
#     gestionada en una evolución posterior.
#   - Sin puerto 22/SSH expuesto: la administración se hace con SSM Session
#     Manager, que no requiere ingress administrativo.
# =============================================================================

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, max(
    length(var.public_subnet_cidrs),
    length(var.private_subnet_cidrs)
  ))
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-vpc"
  })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-igw"
  })
}

# -----------------------------------------------------------------------------
# Subredes
# -----------------------------------------------------------------------------
resource "aws_subnet" "public" {
  count = length(var.public_subnet_cidrs)

  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = local.azs[count.index % length(local.azs)]
  map_public_ip_on_launch = true

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-public-${count.index + 1}"
    Tier = "public"
  })
}

resource "aws_subnet" "private" {
  count = length(var.private_subnet_cidrs)

  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.private_subnet_cidrs[count.index]
  availability_zone       = local.azs[count.index % length(local.azs)]
  map_public_ip_on_launch = false

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-private-${count.index + 1}"
    Tier = "private"
  })
}

# -----------------------------------------------------------------------------
# Tablas de enrutamiento
# -----------------------------------------------------------------------------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Las subredes privadas no tienen ruta por defecto a Internet: no hay NAT
# Gateway (coste recurrente) porque en este hito la persistencia es un volumen
# EBS adjunto al host y no un servicio gestionado en subred privada.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-private-rt"
  })
}

resource "aws_route_table_association" "private" {
  count = length(aws_subnet.private)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# -----------------------------------------------------------------------------
# Grupo de seguridad de la aplicación
# -----------------------------------------------------------------------------
# Reglas inline para que Terraform pueda detectar y revertir reglas añadidas a
# mano (drift), tal como se demuestra en el experimento del Reconciler.
resource "aws_security_group" "app" {
  name_prefix = "${var.name_prefix}-app-"
  description = "Acceso restringido a los puertos de aplicacion desde la IP del operador"
  vpc_id      = aws_vpc.this.id

  dynamic "ingress" {
    for_each = toset(var.app_ports)

    content {
      description = "Puerto de aplicacion ${ingress.value} (solo operador)"
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = [var.allowed_ingress_cidr]
    }
  }

  # Salida abierta: el host necesita descargar paquetes, imágenes de GHCR y
  # hablar con los endpoints de SSM/Secrets Manager.
  egress {
    description = "Salida a Internet para aprovisionamiento y GHCR"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-app-sg"
  })

  lifecycle {
    create_before_destroy = true
  }
}
