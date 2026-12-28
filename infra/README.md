# Infraestructura Terraform — Hitos 3 y 4

Código de aprovisionamiento del laboratorio de OpenCrime en AWS. La explicación
del Hito 3, el experimento del patrón Reconciler y sus evidencias están en
[`../docs/hito3/README.md`](../docs/hito3/README.md). El despliegue continuo,
los roles OIDC, el ciclo de vida apagado por defecto y el RGPD están en
[`../docs/hito4/README.md`](../docs/hito4/README.md).

## Estructura

```text
infra/
├── bootstrap/          # Bucket S3 del estado remoto y bloqueo nativo
├── environments/lab/   # Root module del laboratorio (VPC, EC2, EBS, secretos)
├── modules/
│   ├── network/          # VPC, subredes, rutas y security group
│   ├── storage/          # Volumen EBS cifrado
│   ├── secrets/          # Secrets Manager + contraseñas generadas
│   ├── compute/          # IAM, EC2 y user-data con Docker/Compose
│   └── github_actions/   # OIDC y roles audit/deploy de mínimo privilegio
└── scripts/            # Ciclo de vida y alertas de gasto
    ├── lab-up.ps1
    ├── lab-down.ps1
    └── lab-status.ps1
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

## Ciclo de vida con scripts

Los scripts de PowerShell automatizan el encendido, el apagado y la consulta de
estado. Requieren Terraform ≥ 1.10 y AWS CLI v2 con credenciales.

```powershell
# Encender: backend + laboratorio + alerta de gasto > 0.5 USD
.\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com

# Consultar estado y gasto
.\infra\scripts\lab-status.ps1

# Apagar y destruir todo (incluido el backend S3)
.\infra\scripts\lab-down.ps1

# Apagar conservando el state remoto
.\infra\scripts\lab-down.ps1 -KeepBackend
```

`lab-up.ps1` configura (o actualiza) el budget `crime-board-lab` con avisos por
gasto real y previsto superior a **0.5 USD**. El budget es gratuito y no se
elimina al apagar; sigue vigilando la cuenta. El script detecta tu IP pública,
la usa como único origen permitido y no crea una segunda instancia si ya hay una
activa.

Si PowerShell bloquea la ejecución de scripts:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com
```

Los scripts levantan la **infraestructura** (VPC, EC2, EBS, secretos y, en el
Hito 4, roles OIDC de GitHub Actions). El bucket de estado tiene nombre
determinista por cuenta (`crime-board-tfstate-<account-id>`), por lo que
`TF_STATE_BUCKET` no cambia entre ventanas; `lab-up.ps1` lo pasa
automáticamente al módulo `github_actions` e imprime los ARN `Audit ARN` y
`Deploy ARN`; si aplicas Terraform a mano, define `terraform_state_bucket` en
`terraform.tfvars`. El CIDR del operador se publica como output
`allowed_ingress_cidr` y el CD lo lee del estado, sin secret dinámico. El stack de aplicación se despliega después con
`deploy/compose.prod.yaml` (CD por SSM), o se arranca en local con el
`compose.yaml` del Hito 2:

```bash
aws ssm start-session --target <instance-id>
cd /srv/opencrime/repo
docker compose --env-file /srv/opencrime/.env up -d --build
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
- GitHub Actions usa OIDC, sin claves AWS de larga duración. El rol de auditoría
  solo lee estado/recursos y el de despliegue solo ejecuta SSM sobre la
  instancia; no tiene permisos de `terraform apply`.
- Los values de los secrets de GitHub (`AWS_AUDIT_ROLE_ARN`,
  `AWS_DEPLOY_ROLE_ARN`, `TF_STATE_BUCKET`, `TF_STATE_KEY`,
  `TF_VAR_ALLOWED_INGRESS_CIDR`) no se guardan en el repositorio.

## Apagado obligatorio

La forma recomendada es el script, que destruye laboratorio y backend y verifica
que no queda nada:

```powershell
.\infra\scripts\lab-down.ps1
```

Equivalente manual:

```bash
cd environments/lab
terraform destroy -auto-approve

# Destruir también el backend para coste cero
cd ../../bootstrap
terraform destroy -auto-approve -var=force_destroy_state_bucket=true
```

EC2, EBS, IPv4 pública y Secrets Manager son facturables mientras existan. Crea,
demuestra y destruye en la misma sesión. `lab-down.ps1 -KeepBackend` destruye
el laboratorio (incluidos EBS, secretos y roles OIDC) pero conserva solo el
bucket S3 del estado; no deja la EC2 encendida. El apagado sin opciones
destruye también el backend.

## Verificación

```bash
terraform fmt -check -recursive
terraform validate
```

El repositorio incluye `docs/hito3/evidence/` con las trazas del `apply`,
`destroy`, la prueba de contenedores y el experimento de drift.
