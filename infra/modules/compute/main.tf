# =============================================================================
# Capa de cómputo — host Docker en subred pública, sin SSH
# =============================================================================
# Decisiones:
#   - Amazon Linux 2023 x86_64 (AMI oficial, SSM Agent preinstalado).
#   - Sin key pair ni puerto 22: el acceso administrativo es SSM Session
#     Manager, que usa un canal saliente y evita abrir administración a Internet.
#   - IAM de mínimo privilegio: solo SSM y lectura del secreto de la aplicación.
#   - user-data instala Docker + Compose, monta el volumen de datos y escribe
#     /srv/opencrime/.env con permisos 0600 a partir de Secrets Manager.
# =============================================================================

data "aws_ami" "al2023" {
  count       = var.ami_id == "" ? 1 : 0
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect = "Allow"

    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "host" {
  name_prefix        = "${var.name_prefix}-ec2-"
  description        = "Rol del host Docker de OpenCrime (Hito 3)"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-ec2-role"
  })
}

# SSM Session Manager: administración sin abrir puertos de administración.
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.host.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "secret_read" {
  statement {
    sid    = "ReadApplicationSecret"
    effect = "Allow"

    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.secret_arn]
  }
}

resource "aws_iam_role_policy" "secret_read" {
  name   = "read-application-secret"
  role   = aws_iam_role.host.id
  policy = data.aws_iam_policy_document.secret_read.json
}

resource "aws_iam_instance_profile" "host" {
  name_prefix = "${var.name_prefix}-ec2-"
  role        = aws_iam_role.host.name

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-ec2-profile"
  })
}

resource "aws_instance" "host" {
  ami                         = var.ami_id != "" ? var.ami_id : data.aws_ami.al2023[0].id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.security_group_id]
  iam_instance_profile        = aws_iam_instance_profile.host.name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    aws_region     = var.aws_region
    secret_arn     = var.secret_arn
    project_name   = var.project_name
    repository_url = var.repository_url
    ghcr_image_tag = var.ghcr_image_tag
  })

  # Un cambio en user-data reemplaza la instancia: el volumen de datos se
  # reengancha y conserva la información (el script no reformatea si ya hay
  # sistema de archivos).
  user_data_replace_on_change = true

  root_block_device {
    volume_size           = var.root_volume_size_gb
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-docker-host"
    Role = "container-host"
  })

  depends_on = [
    aws_iam_instance_profile.host,
    aws_iam_role_policy.secret_read,
  ]
}

# El volumen se crea en el módulo storage y se adjunta aquí para evitar un
# ciclo entre cómputo y persistencia.
resource "aws_volume_attachment" "data" {
  device_name = var.device_name
  volume_id   = var.volume_id
  instance_id = aws_instance.host.id
}
