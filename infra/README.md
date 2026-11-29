# Infraestructura Terraform — Hito 3

Código de aprovisionamiento del laboratorio de OpenCrime en AWS. La explicación
completa, el experimento del patrón Reconciler y las evidencias están en
[`../docs/hito3/README.md`](../docs/hito3/README.md).

## Estructura

```text
infra/
├── bootstrap/          # Bucket S3 del estado remoto y bloqueo nativo
├── environments/lab/   # Root module del laboratorio (VPC, EC2, EBS, secretos)
└── modules/
    ├── network/        # VPC, subredes, rutas y security group
    ├── storage/        # Volumen EBS cifrado
    ├── secrets/        # Secrets Manager + contraseñas generadas
    └── compute/        # IAM, EC2 y user-data con Docker/Compose
```

## Puesta en marcha

```bash
# 1. Backend remoto (una vez por cuenta/región)
cd bootstrap
terraform init
terraform apply
terraform output -raw backend_config

# 2. Entorno de laboratorio
cd ../environments/lab
cp backend.hcl.example backend.hcl     # pegar la salida anterior
cp terraform.tfvars.example terraform.tfvars
# editar allowed_ingress_cidr con tu IP pública /32

terraform init -backend-config=backend.hcl
terraform plan -out=hito3.tfplan
terraform apply hito3.tfplan
terraform output
```

## Reglas de seguridad

- **Nunca** subas `terraform.tfstate`, `*.tfplan`, `*.tfvars` ni `backend.hcl`.
  Ya están en `.gitignore`.
- Los secretos se generan en el `apply` y viven en AWS Secrets Manager. El host
  los lee con un rol que solo tiene `secretsmanager:GetSecretValue` sobre ese
  secreto.
- No hay SSH ni key pair: el acceso es `aws ssm start-session --target <id>`.
- El security group solo abre 8000-8004 al CIDR del operador (`/32`). No uses
  `0.0.0.0/0` (el módulo lo rechaza).

## Apagado obligatorio

```bash
cd environments/lab
terraform destroy -auto-approve

# Opcional: destruir también el backend para coste cero
cd ../../bootstrap
terraform destroy -auto-approve -var=force_destroy_state_bucket=true
```

EC2, EBS, IPv4 pública y Secrets Manager son facturables mientras existan. Crea,
demuestra y destruye en la misma sesión.

## Verificación

```bash
terraform fmt -check -recursive
terraform validate
```

El repositorio incluye `docs/hito3/evidence/` con las trazas del `apply`,
`destroy`, la prueba de contenedores y el experimento de drift.
