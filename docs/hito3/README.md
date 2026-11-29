# Hito 3 — Aprovisionamiento con Terraform y verificación del patrón Reconciler

> **Estado:** completado y verificado en AWS (`eu-west-1`) el 29/11/2026.
> La infraestructura se destruyó al terminar el experimento: **0 recursos
> facturables activos** y **0,00 USD de gasto real** notificado por el
> presupuesto de la cuenta. Las trazas y capturas se conservan en
> [`evidence/`](evidence/).

Este documento cubre los entregables del Hito 3:

| Entregable | Dónde está |
|---|---|
| Terraform modular (`main.tf`, `variables.tf`, `outputs.tf`, `providers.tf`) | [`infra/`](../../infra/) |
| Red: VPC, subredes públicas/privadas, rutas y security group | [`infra/modules/network`](../../infra/modules/network) |
| Cómputo: EC2 preparada para contenedores + Docker/Compose | [`infra/modules/compute`](../../infra/modules/compute) |
| Persistencia: volumen EBS cifrado | [`infra/modules/storage`](../../infra/modules/storage) |
| Estado remoto y bloqueo | [`infra/bootstrap`](../../infra/bootstrap) + [`backend.hcl.example`](../../infra/environments/lab/backend.hcl.example) |
| Secretos e IAM de mínimo privilegio | [`infra/modules/secrets`](../../infra/modules/secrets) + [`infra/modules/compute`](../../infra/modules/compute) |
| Experimento Reconciler y teardown | Este README + [`evidence/06-reconciler.txt`](evidence/06-reconciler.txt) + [`evidence/07-teardown.txt`](evidence/07-teardown.txt) |

## 1. Resumen de la solución

Se aprovisiona un laboratorio desechable en AWS con Terraform:

- **Proveedor:** AWS, región `eu-west-1` (Irlanda), cuenta de estudiante.
- **Red:** VPC `10.42.0.0/16`, una subred pública con Internet Gateway y dos
  subredes privadas sin NAT (reservadas para una futura base de datos gestionada).
- **Cómputo:** una instancia `t3.micro` con Amazon Linux 2023, Docker 25 y Docker
  Compose v2, sin key pair y **sin puerto 22 abierto**. La administración se hace
  con **SSM Session Manager / Run Command**.
- **Persistencia:** volumen EBS `gp3` de 8 GiB, cifrado, adjunto a la instancia y
  montado en `/srv/opencrime-data`.
- **Secretos:** AWS Secrets Manager con contraseñas generadas en el `apply`; el
  rol de la instancia solo puede leer ese secreto.
- **Estado:** backend S3 con versionado, cifrado AES256, bloqueo público y
  bloqueo nativo de estado (`use_lockfile = true`).
- **Coste:** presupuesto de 1 USD en la cuenta; recursos elegidos para minimizar
  el gasto (sin NAT Gateway, sin RDS, sin ALB). La sesión completa costó menos de
  lo que el presupuesto puede medir y el gasto real quedó en 0,00 USD.

## 2. Decisión de proveedor y arquitectura de bajo coste

### 2.1 Por qué AWS y no otra opción

Se compararon tres alternativas:

| Opción | Ventaja | Motivo para descartarla en este hito |
|---|---|---|
| **AWS (elegida)** | Capa gratuita/créditos, Terraform maduro, S3 + IAM + SSM, presupuesto ya configurado | — |
| Nube privada propia | Control total, sin factura cloud | Requiere hardware y electricidad; no demuestra aprovisionamiento elástico ni estado remoto gestionado |
| Otro proveedor público | Alternativas válidas | La cuenta y las credenciales disponibles ya estaban en AWS; cambiar añadía fricción sin mejorar el entregable |

La región `eu-west-1` se eligió por cercanía y por ser la configurada en el
perfil de AWS CLI del operador.

### 2.2 Arquitectura de mínimo coste

| Decisión | Por qué |
|---|---|
| `t3.micro` en lugar de una instancia mayor | Suficiente para validar Docker y el arranque de un contenedor; elegible para capa gratuita en muchas cuentas |
| EBS `gp3` de 8 GiB en lugar de RDS | Persistencia real, cifrada y barata; RDS añade coste recurrente y no es necesario para verificar el host de contenedores |
| Sin NAT Gateway | Un NAT cuesta ~0,045 USD/h y no aporta valor en este laboratorio; las subredes privadas quedan sin salida y documentadas como reserva |
| Sin ALB/API Gateway | El Hito 3 valida IaC y ejecución de contenedores, no el borde HTTP; el balanceo/TLS queda para una fase posterior |
| Sin Elastic IP | La IP pública es efímera y se libera al destruir; evita un recurso reservado |
| SSM en lugar de SSH | Elimina el puerto administrativo y las claves; el agente usa un canal saliente |
| Secretos en Secrets Manager | No hay contraseñas en Git ni en `user_data`; el rol lee solo el secreto de la aplicación |

### 2.3 Estimación de coste

Precios públicos orientativos de `eu-west-1` en la fecha del laboratorio:

| Recurso | Precio aproximado | Horas de laboratorio | Coste aproximado |
|---|---|---|---|
| EC2 `t3.micro` Linux on-demand | 0,0114 USD/h | 2 h | 0,023 USD |
| EBS `gp3` 8 GiB | 0,08 USD/GB-mes | 2 h | 0,002 USD |
| IPv4 pública | 0,005 USD/h | 2 h | 0,010 USD |
| Secrets Manager | 0,40 USD/secreto-mes | 2 h | 0,001 USD |
| S3 de estado (< 1 MB) | 0,023 USD/GB-mes | 2 h | < 0,001 USD |
| **Total** | | | **≈ 0,036 USD** |

No se aprovisionaron NAT Gateway, RDS, ALB, snapshots automáticos ni IPs
elásticas. El presupuesto **`My Zero-Spend Budget` de 1 USD** de la cuenta
quedó como red de seguridad; la consulta final devolvió `ActualSpend = 0.0 USD`
y `ForecastedSpend = 0.002 USD` (ventana de facturación, sin recursos activos).

## 3. Arquitectura desplegada

![Arquitectura AWS del Hito 3](architecture.png)

> **Figura 1.** Topología del laboratorio. La línea discontinua naranja
> representa el canal saliente del agente SSM; no hay ingress administrativo.

Componentes:

- **Operador:** ejecuta Terraform desde su equipo con credenciales AWS. El
  security group solo admite los puertos de aplicación desde su IP `/32`.
- **VPC:** `10.42.0.0/16`, DNS habilitado, Internet Gateway y tabla de rutas
  pública. Las subredes privadas no tienen ruta por defecto (sin NAT).
- **Host Docker:** Amazon Linux 2023, Docker 25.0.14, Compose v2.29.7, usuario
  `ec2-user`, agente SSM, IMDSv2 obligatorio y sin key pair.
- **Datos:** EBS `gp3` de 8 GiB cifrado, montado por UUID en
  `/srv/opencrime-data`; el script de arranque no formatea si ya hay sistema de
  archivos, de modo que un reemplazo de instancia conserva los datos.
- **Plataforma:** Secrets Manager para credenciales, IAM para lectura mínima,
  S3 para el estado de Terraform y SSM para administración.

## 4. Estructura del código Terraform

```text
infra/
├── bootstrap/                    # Bucket S3 del estado + bloqueo (estado local)
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── providers.tf
│   └── terraform.tfvars.example
├── environments/lab/             # Root module del laboratorio
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── providers.tf
│   ├── backend.tf                # backend "s3" {} parcial
│   ├── backend.hcl.example
│   └── terraform.tfvars.example
└── modules/
    ├── network/                  # VPC, subredes, rutas y security group
    ├── storage/                  # Volumen EBS cifrado
    ├── secrets/                  # Secrets Manager + random_password
    └── compute/                  # IAM, EC2 y user-data
        └── templates/user_data.sh.tftpl
```

Cada módulo declara su propio `providers.tf` con la versión del provider y el
root module centraliza la configuración de AWS. Los recursos usan `default_tags`
para que todas las etiquetas (`Project`, `Environment`, `Hito`, `ManagedBy`,
`Owner`) sean consistentes.

## 5. Capa de red y seguridad perimetral

### 5.1 Recursos

| Recurso | Valor | Evidencia |
|---|---|---|
| VPC | `10.42.0.0/16`, DNS hostnames | [`evidence/02-network-security.txt`](evidence/02-network-security.txt) |
| Subred pública | `10.42.10.0/24`, `eu-west-1a`, IP pública automática | idem |
| Subredes privadas | `10.42.20.0/24`, `10.42.21.0/24`, sin NAT | idem |
| Internet Gateway | `0.0.0.0/0` solo en la tabla pública | idem |
| Security group | ingress TCP 8000-8004 desde la IP del operador `/32` | idem |
| SSH | **sin regla de entrada para el puerto 22** | idem (último comando: `0`) |

Las reglas de ingress se declaran **inline** en `aws_security_group` para que
Terraform pueda observar reglas añadidas fuera de código (drift) y eliminarlas
en el `apply`.

### 5.2 Acceso administrativo sin SSH

La instancia no tiene `key_name` ni puerto 22. El acceso se realiza con:

```bash
aws ssm start-session --target <instance-id> --region eu-west-1
```

El rol `AmazonSSMManagedInstanceCore` permite al agente abrir el canal saliente.
En el laboratorio se usó `aws ssm send-command` para ejecutar las verificaciones
sin abrir ningún puerto.

> **Nota:** el CIDR del operador se sustituye por `203.0.113.10/32` en la
> documentación y en las capturas. La IP real solo se usó en el `terraform.tfvars`
> local, que está ignorado por Git.

## 6. Capa de cómputo y contenedores

### 6.1 Instancia y arranque

`user_data.sh.tftpl` realiza estas tareas de forma idempotente:

1. Instala Docker, Git, `jq`, `unzip` y AWS CLI v2; habilita Docker y SSM.
2. Descarga Docker Compose v2.29.7 y lo instala como plugin del CLI.
3. Localiza el volumen EBS distinto del disco raíz, lo formatea solo si está
   vacío, lo monta por UUID en `/srv/opencrime-data` y lo añade a `/etc/fstab`.
4. Lee el JSON de Secrets Manager y escribe `/srv/opencrime/.env` con permisos
   `0600` y propietario `ec2-user`.
5. Clona el repositorio en `/srv/opencrime/repo` (solo para disponer de
   `compose.yaml`; no se ejecuta el stack completo).
6. Deja un marcador `/srv/opencrime/bootstrap-complete` con versiones y estado
   del montaje para verificarlo por SSM.

En la ejecución real se obtuvo:

```text
completed_at=2026-11-29T15:56:33+00:00
data_device=/dev/nvme1n1
data_dir=/srv/opencrime-data
docker=Docker version 25.0.14, build 0bab007
compose=Docker Compose version v2.29.7
env_file_mode=600 ec2-user:ec2-user
mount=/srv/opencrime-data /dev/nvme1n1 ext4
```

### 6.2 Verificación de que puede ejecutar contenedores del Hito 2

Se usó una etiqueta **inmutable** ya publicada por el CI:

```text
ghcr.io/mamarco13/crime-board/level-management-service:sha-eb9556e
```

Desde la instancia, por SSM:

```bash
docker login ghcr.io -u <usuario> --password-stdin
docker pull ghcr.io/mamarco13/crime-board/level-management-service:sha-eb9556e
docker run -d --name opencrime-smoke -p 8000:8000 \
  ghcr.io/mamarco13/crime-board/level-management-service:sha-eb9556e
curl -fsS http://127.0.0.1:8000/health
```

Resultado (traza completa en [`evidence/05-container-execution.txt`](evidence/05-container-execution.txt)):

| Comprobación | Resultado |
|---|---|
| Pull desde GHCR | Correcto, digest `sha256:336703a0…f695` |
| Imagen | `ghcr.io/mamarco13/crime-board/level-management-service:sha-eb9556e` |
| Usuario del contenedor | `10001:10001` (no root) |
| Health check | `healthy` |
| Respuesta HTTP | `{"status":"ok","service":"level-management"}` |

**No se modificaron `compose.yaml`, `compose.dev.yaml` ni
`.github/workflows/ci.yml`.** La prueba se hizo con un `docker run` externo al
Compose, precisamente para no alterar los artefactos del Hito 2.

## 7. Capa de persistencia

- Volumen **EBS `gp3` de 8 GiB**, `encrypted = true`, en la misma AZ que la
  instancia (`eu-west-1a`).
- Se adjunta como `/dev/sdf` (en Nitro aparece como `/dev/nvme1n1`) y se monta
  en `/srv/opencrime-data`.
- El script comprueba `blkid` antes de formatear: si el volumen ya tiene un
  sistema de archivos, **no lo borra**. Esto permite reemplazar la instancia sin
  perder datos.
- En el laboratorio no se configuraron snapshots automáticos ni AWS Backup para
  no añadir coste. En producción se añadiría una política de snapshots, cifrado
  con KMS CMK y una prueba de restauración (RTO/RPO).
- Evidencia: [`evidence/03-storage.txt`](evidence/03-storage.txt) y
  [`evidence/aws-ebs-encrypted.jpeg`](evidence/aws-ebs-encrypted.jpeg).

## 8. Estado remoto y bloqueo

### 8.1 Backend

`infra/bootstrap` crea, una sola vez por cuenta/región:

- bucket S3 con nombre único (`crime-board-tfstate-<sufijo>`),
- versionado habilitado,
- cifrado por defecto AES256,
- bloqueo completo de acceso público,
- política que deniega HTTP sin TLS y `PutObject` sin cifrado.

El backend del entorno se declara de forma parcial en `backend.tf` y los valores
se inyectan con `-backend-config=backend.hcl`. El archivo `backend.hcl` está
ignorado por Git; solo se versiona `backend.hcl.example`.

```hcl
bucket       = "crime-board-tfstate-<sufijo>"
key          = "hito3/lab/terraform.tfstate"
region       = "eu-west-1"
encrypt      = true
use_lockfile = true
```

`use_lockfile = true` activa el **bloqueo nativo de S3** (Terraform ≥ 1.10):
el objeto `.tflock` se crea con una escritura condicional y se elimina al
terminar. No se necesita DynamoDB, lo que reduce coste y superficie.

### 8.2 Aislamiento de secretos y artefactos

`.gitignore` excluye:

```text
**/.terraform/*
*.tfstate
*.tfstate.*
*.tfplan
*.tfvars
backend.hcl
.terraformrc
```

Se versionan únicamente las plantillas `*.tfvars.example` y
`backend.hcl.example`. El estado real vive en S3, nunca en el repositorio.

Evidencia: [`evidence/01-remote-state.txt`](evidence/01-remote-state.txt)
(versionado, cifrado, bloqueo público y objeto de estado).

> En este laboratorio el bucket de estado se destruyó al final para dejar la
> cuenta a coste cero. En un entorno real se conservaría con `prevent_destroy`,
> KMS CMK, registro de accesos y una política de retención.

## 9. Secretos e IAM de mínimo privilegio

`infra/modules/secrets` genera con `random_password` y guarda en un único JSON:

| Clave | Uso |
|---|---|
| `POSTGRES_USER`, `POSTGRES_DB`, `POSTGRES_PASSWORD` | PostgreSQL del Compose |
| `REDIS_PASSWORD` | Redis del Compose |
| `APP_SECRET_KEY` | Secreto general de la aplicación |
| `JWT_SECRET_KEY` | Firma/verificación de JWT |
| `INTERNAL_API_KEY` | Llamadas internas entre microservicios |

El secreto se llama `crime-board-hito3-lab/app` y tiene
`recovery_window_in_days = 0` para que el `destroy` lo elimine inmediatamente.
El rol de la instancia tiene:

- `AmazonSSMManagedInstanceCore` (administración),
- una política inline con **solo** `secretsmanager:GetSecretValue` sobre el ARN
  de ese secreto.

El host escribe `/srv/opencrime/.env` con `umask 077`, propietario
`ec2-user:ec2-user` y modo `600`. **No hay credenciales en el repositorio, en
`user_data` ni en las capturas.**

Evidencia: [`evidence/04-secrets-iam.txt`](evidence/04-secrets-iam.txt) y
[`evidence/aws-secret-manager.jpeg`](evidence/aws-secret-manager.jpeg).

> El valor del secreto queda en el estado remoto de Terraform, cifrado en S3. En
> una organización real se usaría un KMS CMK, rotación automática y lectura
> directa desde el runtime.

## 10. Experimento del patrón Reconciler

El experimento se hizo sobre un recurso seguro y reversible: la etiqueta `Name`
de la instancia. No se modificó el tamaño, la red ni el volumen, para no
introducir indisponibilidad.

### Fase 1 — Estado deseado

Tras el `apply`, `terraform plan` no muestra cambios:

```text
No changes. Your infrastructure matches the configuration.
```

Captura del estado inicial:
[`evidence/aws-tags-desired.jpeg`](evidence/aws-tags-desired.jpeg).

### Fase 2 — Inducción de drift

Desde la CLI de AWS, fuera de Terraform:

```bash
aws ec2 create-tags \
  --resources i-0aa6b34a978482659 \
  --tags Key=Name,Value=DRIFT-DEMO-CAMBIADO
```

La consola muestra el nombre alterado:
[`evidence/aws-drift-tag.jpeg`](evidence/aws-drift-tag.jpeg).

### Fase 3 — Observación

```bash
terraform plan -no-color
```

Salida relevante:

```text
# module.compute.aws_instance.host will be updated in-place
~ resource "aws_instance" "host" {
    ~ tags = {
        ~ "Name" = "DRIFT-DEMO-CAMBIADO" -> "crime-board-hito3-lab-docker-host"
      }
  }

Plan: 0 to add, 1 to change, 0 to destroy.
```

Terraform identifica la discrepancia exacta entre el estado real y el declarado.

### Fase 4 — Reconciliación

```bash
terraform apply drift.tfplan
```

```text
module.compute.aws_instance.host: Modifying... [id=i-0aa6b34a978482659]
module.compute.aws_instance.host: Modifications complete after 2s
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

Después, la etiqueta vuelve a `crime-board-hito3-lab-docker-host` y un nuevo
`plan` confirma que no hay diferencias. La traza completa está en
[`evidence/06-reconciler.txt`](evidence/06-reconciler.txt).

## 11. Teardown y control de coste

### 11.1 Destrucción

```bash
cd infra/environments/lab
terraform destroy -auto-approve
```

Resultado: **25 recursos destruidos**. Después se destruyó el bootstrap del
backend (7 recursos) con `force_destroy_state_bucket=true` para no dejar el
bucket S3:

```bash
cd infra/bootstrap
terraform destroy -auto-approve -var=force_destroy_state_bucket=true
```

### 11.2 Auditoría posterior

```text
$ aws ec2 describe-instances --filters "Name=instance-state-name,Values=pending,running,stopping,stopped"
[]

$ aws ec2 describe-volumes
[]

$ aws secretsmanager list-secrets
[]

$ aws ec2 describe-addresses
[]

$ aws ec2 describe-vpcs --filters "Name=is-default,Values=false"
[]

$ aws dynamodb list-tables
{"TableNames": []}
```

No quedan instancias, volúmenes, IPs elásticas, VPC, secretos ni tablas del
Hito 3. La traza completa está en
[`evidence/07-teardown.txt`](evidence/07-teardown.txt).

### 11.3 Coste residual

| Concepto | Estado |
|---|---|
| Instancia EC2 | Destruida |
| Volumen EBS | Destruido |
| IPv4 pública | Liberada |
| Secrets Manager | Eliminado (ventana 0) |
| Bucket de estado | Destruido tras la evidencia |
| NAT / ALB / RDS / snapshots | Nunca aprovisionados |
| Presupuesto | `My Zero-Spend Budget` 1 USD, gasto real 0,00 USD |

La estimación de 2 h de laboratorio era ≈ 0,036 USD. El presupuesto devolvió
`ActualSpend = 0.0 USD`; la previsión de `0.002 USD` es la ventana de
facturación, no un recurso activo.

## 12. Cómo reproducirlo

### Requisitos

- Terraform ≥ 1.10 (para `use_lockfile`).
- AWS CLI v2 con credenciales que puedan crear VPC, EC2, EBS, IAM, Secrets
  Manager y S3.
- Acceso de lectura a las imágenes de GHCR (públicas o con un token de solo
  lectura).
- Docker no es necesario en el equipo del operador: se instala en la instancia.

### Pasos

```bash
# 1. Backend remoto (una vez por cuenta/región)
cd infra/bootstrap
terraform init
terraform apply
terraform output -raw backend_config

# 2. Configurar el entorno de laboratorio
cd ../environments/lab
cp backend.hcl.example backend.hcl     # pegar la salida anterior
cp terraform.tfvars.example terraform.tfvars
# editar allowed_ingress_cidr con tu IP pública /32

# 3. Inicializar con el backend remoto y aplicar
terraform init -backend-config=backend.hcl
terraform plan -out=hito3.tfplan
terraform apply hito3.tfplan
terraform output
```

Para la prueba de contenedores:

```bash
aws ssm start-session --target "$(terraform output -raw instance_id)"
# dentro de la instancia:
docker login ghcr.io -u <usuario> --password-stdin
docker run -d --name smoke -p 8000:8000 \
  ghcr.io/mamarco13/crime-board/level-management-service:sha-eb9556e
curl -fsS http://127.0.0.1:8000/health
```

Para el drift y la reconciliación, seguir las fases de la sección 10.

### Apagado obligatorio

```bash
cd infra/environments/lab
terraform destroy -auto-approve

# Opcional para coste cero: destruir también el backend
cd ../../bootstrap
terraform destroy -auto-approve -var=force_destroy_state_bucket=true
```

> **Aviso:** no dejes la instancia encendida. Aunque `t3.micro` sea pequeño,
> EC2, EBS, IPv4 y Secrets Manager son recursos facturables. El flujo está
> diseñado para crear, demostrar y destruir en la misma sesión.

## 13. Limitaciones y siguientes pasos

- **Sin NAT Gateway:** las subredes privadas no tienen salida. Es deliberado
  para coste cero; si se añade RDS en subred privada, habrá que añadir NAT o
  VPC endpoints.
- **Persistencia en EBS, no RDS:** válido para el laboratorio; en producción se
  migraría a RDS/ElastiCache con backups, Multi-AZ y cifrado con KMS CMK.
- **Sin ALB/TLS:** el host expone los puertos de aplicación solo al CIDR del
  operador. Un ALB con ACM y un API Gateway serían el siguiente paso.
- **Sin autoescalado:** una sola instancia. El Hito 2 ya prepara imágenes
  inmutables; el despliegue orquestado queda para una fase posterior.
- **Backend destruido:** se hizo para garantizar coste cero. En un entorno real
  se conservaría con `prevent_destroy`, KMS CMK, access logging y retención.
- **Secretos en estado:** el JSON queda cifrado en S3. Para producción, usar
  KMS CMK + rotación + External Secrets o similar.
- **GHCR privado:** las imágenes del Hito 2 no son públicas. La prueba usó un
  token de lectura; una alternativa es hacer públicos los paquetes o usar un
  token de solo `read:packages` inyectado en tiempo de ejecución.

## 14. Trazabilidad con GitHub

| Issue | Historia / tarea | Evidencia | Estado |
|---|---|---|---|
| [#17](https://github.com/Mamarco13/Crime-Board/issues/17) | Decidir proveedor y arquitectura de bajo coste | Sección 2 | Completada |
| [#18](https://github.com/Mamarco13/Crime-Board/issues/18) | Preparar estructura Terraform y estado remoto | Sección 8 + `infra/` | Completada |
| [#19](https://github.com/Mamarco13/Crime-Board/issues/19) | Aprovisionar red y cómputo mínimo | Sección 5 y 6 | Completada |
| [#20](https://github.com/Mamarco13/Crime-Board/issues/20) | Aprovisionar persistencia de datos | Sección 7 | Completada |
| [#21](https://github.com/Mamarco13/Crime-Board/issues/21) | Gestionar secretos e inyección de credenciales | Sección 9 | Completada |
| [#22](https://github.com/Mamarco13/Crime-Board/issues/22) | Verificar que el despliegue puede ejecutar contenedores | Sección 6.2 | Completada |
| [#23](https://github.com/Mamarco13/Crime-Board/issues/23) | Demostrar detección y reconciliación de drift | Sección 10 | Completada |
| [#24](https://github.com/Mamarco13/Crime-Board/issues/24) | Verificar destrucción y cierre de costes | Sección 11 | Completada |

Milestone: **Hito 3 — IaC y Reconciler**.
Etiquetas usadas: `user-story`, `terraform`, `infraestructure`, `security`,
`documentation`, `testing`.

## 15. Índice de evidencias

### Trazas de comandos

- [`evidence/01-remote-state.txt`](evidence/01-remote-state.txt) — backend S3,
  versionado, cifrado, bloqueo público y estado remoto.
- [`evidence/02-network-security.txt`](evidence/02-network-security.txt) — VPC,
  subredes, rutas, security group y comprobación de que no hay puerto 22.
- [`evidence/03-storage.txt`](evidence/03-storage.txt) — volumen EBS cifrado y
  adjunto a la instancia.
- [`evidence/04-secrets-iam.txt`](evidence/04-secrets-iam.txt) — metadatos del
  secreto y política IAM (sin valores sensibles).
- [`evidence/05-container-execution.txt`](evidence/05-container-execution.txt) —
  pull de GHCR, ejecución no-root, health check y digest.
- [`evidence/06-reconciler.txt`](evidence/06-reconciler.txt) — las cuatro fases
  del experimento de drift.
- [`evidence/07-teardown.txt`](evidence/07-teardown.txt) — `terraform destroy`,
  auditoría posterior y coste residual.
- [`evidence/10-terraform-state-list.txt`](evidence/10-terraform-state-list.txt) —
  inventario de recursos gestionados.

### Capturas de la consola AWS

| Captura | Qué demuestra |
|---|---|
| [`aws-ec2-instance.jpeg`](evidence/aws-ec2-instance.jpeg) | Instancia `t3.micro` en ejecución |
| [`aws-tags-desired.jpeg`](evidence/aws-tags-desired.jpeg) | Estado deseado de etiquetas |
| [`aws-drift-tag.jpeg`](evidence/aws-drift-tag.jpeg) | Drift inducido en `Name` |
| [`aws-security-group-rules.jpeg`](evidence/aws-security-group-rules.jpeg) | Puertos 8000/8002 y origen restringido |
| [`aws-ebs-encrypted.jpeg`](evidence/aws-ebs-encrypted.jpeg) | Volumen `gp3` cifrado |
| [`aws-secret-manager.jpeg`](evidence/aws-secret-manager.jpeg) | Secreto gestionado y cifrado |
| [`aws-budget.jpeg`](evidence/aws-budget.jpeg) | Presupuesto de 1 USD y gasto 0,00 USD |

> Las capturas y trazas sustituyen el ID de cuenta y la IP del operador por
> placeholders. Los valores originales no se publican en el repositorio.
