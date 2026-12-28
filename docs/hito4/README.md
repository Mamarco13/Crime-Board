# Hito 4 — Despliegue Continuo, Reconciliación Automatizada y Seguridad

> **Estado:** completado y verificado en AWS (`eu-west-1`) el 27–28/12/2026. CI → CD automático, auditoría Reconciler (limpia y con deriva bloqueada), despliegue inmutable, rollback live, secrets estables, IAM/OIDC, RGPD y teardown están documentados en [`evidence/`](evidence/). Las ventanas se ejecutaron con `CD_ENABLED=true` y se dejó en `false`; todos los recursos AWS fueron destruidos.

Este documento amplía los hitos 1, 2 y 3 sin reemplazarlos. El entorno local del
Hito 2 sigue usando `compose.yaml`; el Hito 3 conserva su infraestructura
Terraform en `infra/` y sus evidencias; el Hito 4 añade el despliegue continuo,
la auditoría del Reconciler, el acceso OIDC de mínimo privilegio y el cierre
del borrado RGPD entre servicios.

## 1. Arquitectura de despliegue

```text
push aprobado a main
        │
        ▼
CI — lint, tests, validación de Compose y build/push a GHCR
        │  workflow_run success
        ▼
CD (CD_ENABLED=true)
  ├─ guard    → comprueba evento push, repositorio, rama main y variable
  ├─ audit    → terraform plan -detailed-exitcode (OIDC rol auditoría)
  ├─ deploy   → SSM Run Command en la EC2 ya encendida (OIDC rol despliegue)
  ├─ verify   → tag activo, healthchecks y proxy Nginx
  └─ rollback → restaura el tag anterior si verify falla
```

- **Imágenes:** GHCR con el tag inmutable `sha-<7>` del commit de CI. `latest`
  se conserva como alias, pero CD nunca lo usa para desplegar.
- **Cómputo:** la EC2 del Hito 3 en `eu-west-1`, con Docker Compose y acceso
  administrativo exclusivamente por SSM (sin SSH ni clave SSH).
- **Frontend:** imagen Nginx sin privilegios que sirve la SPA y actúa de proxy
  de mismo origen (`/svc/<servicio>/...`). Solo publica loopback
  `127.0.0.1:8080`; para la demo se accede mediante túnel SSM.
- **Persistencia:** PostgreSQL y Redis montan datos en
  `/srv/opencrime-data/postgres` y `/srv/opencrime-data/redis`, dentro del EBS
  cifrado del Hito 3.
- **Estado Terraform:** S3 con bloqueo nativo (`use_lockfile = true`). El
  bucket se conserva entre sesiones con `lab-down.ps1 -KeepBackend`; al
  finalizar el hito se destruye con el apagado definitivo.
- **Sin despliegue desde PRs:** `pull_request` solo ejecuta lint/tests y nunca
  publica imágenes ni asume roles.

## 2. Archivos principales

| Área | Archivo |
|---|---|
| Compose de producción sin `build:` | [`deploy/compose.prod.yaml`](../../deploy/compose.prod.yaml) |
| Imagen y proxy del frontend | [`frontend/Dockerfile`](../../frontend/Dockerfile), [`frontend/nginx.conf`](../../frontend/nginx.conf), [`frontend/config.prod.js`](../../frontend/config.prod.js) |
| CI actualizado | [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) |
| CD con auditoría, deploy, verify y rollback | [`.github/workflows/cd.yml`](../../.github/workflows/cd.yml) |
| OIDC y roles IAM | [`infra/modules/github_actions/`](../../infra/modules/github_actions/) |
| Integración Terraform del Hito 4 | [`infra/environments/lab/main.tf`](../../infra/environments/lab/main.tf) |
| Ciclo de vida y costes | [`infra/scripts/lab-up.ps1`](../../infra/scripts/lab-up.ps1), [`infra/scripts/lab-down.ps1`](../../infra/scripts/lab-down.ps1) |
| Borrado RGPD entre servicios | `services/user-service/app/{progress,ratings,levels}.py`, endpoints internos de Rating y Level Management |
| Inventario RGPD | [`docs/hito4/rgpd.md`](rgpd.md) |

## 3. Trabajo realizado y correspondencia con issues

| Issue | Implementación | Evidencia local | Evidencia AWS |
|---|---|---|---|
| [#31](https://github.com/Mamarco13/Crime-Board/issues/31) Ciclo de vida y coste | `lab-up.ps1` pasa el bucket y muestra ARN; `cd.yml` no aprovisiona; documentación de `-KeepBackend` | Scripts revisados y sintaxis PowerShell validada | [`evidence/07-teardown.txt`](evidence/07-teardown.txt) |
| [#32](https://github.com/Mamarco13/Crime-Board/issues/32) Imágenes inmutables | Matriz CI con contexto/Dockerfile explícitos; `frontend/Dockerfile`; validación sin `build:` | Build local de la imagen frontend correcto | [`evidence/01-ci-cd-pipeline.txt`](evidence/01-ci-cd-pipeline.txt), [`evidence/05-ghcr-images.txt`](evidence/05-ghcr-images.txt) |
| [#33](https://github.com/Mamarco13/Crime-Board/issues/33) Compose de producción | `deploy/compose.prod.yaml`, `config.js`/`config.prod.js`, Nginx, subdirectorios EBS en `user_data.sh.tftpl` | `docker compose config` válido con variables de entorno | [`evidence/03-deploy-verify.txt`](evidence/03-deploy-verify.txt) |
| [#34](https://github.com/Mamarco13/Crime-Board/issues/34) OIDC y mínimo privilegio | Módulo `github_actions` con roles audit/deploy separados y confianza limitada a la rama `main` (subject inmutable con IDs y formato legacy) | `terraform fmt` y `terraform validate` correctos | [`evidence/04-security-rgpd.txt`](evidence/04-security-rgpd.txt) |
| [#35](https://github.com/Mamarco13/Crime-Board/issues/35) Auditoría Reconciler | Job `audit`: `terraform plan -detailed-exitcode`; exit 0 sigue, 1 falla, 2 bloquea | Workflow validado sintácticamente | [`evidence/02-reconciler-audit-drift.txt`](evidence/02-reconciler-audit-drift.txt) |
| [#36](https://github.com/Mamarco13/Crime-Board/issues/36) Deploy SSM/verify/rollback | Jobs `deploy`, `verify`, `rollback` con polling SSM y tags en la instancia | Workflow validado sintácticamente | [`evidence/01-ci-cd-pipeline.txt`](evidence/01-ci-cd-pipeline.txt), [`evidence/03-deploy-verify.txt`](evidence/03-deploy-verify.txt), [`evidence/08-rollback-test.txt`](evidence/08-rollback-test.txt) |
| [#37](https://github.com/Mamarco13/Crime-Board/issues/37) Borrado RGPD | Purga de valoraciones, anonimización de autoría y coordinación en User Service; logs sin nombres | Pruebas de rating (6), user (7) y level (21) en verde | [`evidence/06-rgpd-live-delete.txt`](evidence/06-rgpd-live-delete.txt) |
| [#38](https://github.com/Mamarco13/Crime-Board/issues/38) Documentación y apagado | Este README, `rgpd.md`, README principal e `infra/README.md` | Revisión de enlaces y comandos | [`evidence/01`–`09`](evidence/) y [`evidence/07-teardown.txt`](evidence/07-teardown.txt) |

## 4. Secrets y variables de GitHub

Configurar en `Mamarco13/Crime-Board` → Settings → Secrets and variables → Actions.

**Repository secrets** (valores fuera del repositorio):

| Secret | Uso |
|---|---|
| `AWS_AUDIT_ROLE_ARN` | ARN que imprime `lab-up.ps1` como `Audit ARN` |
| `AWS_DEPLOY_ROLE_ARN` | ARN que imprime `lab-up.ps1` como `Deploy ARN` |
| `TF_STATE_BUCKET` | Bucket S3 determinista del estado: `crime-board-tfstate-815018697615` |
| `TF_STATE_KEY` | Clave fija del estado: `hito3/lab/terraform.tfstate` |

**Repository variables:**

| Variable | Valor inicial | Descripción |
|---|---|---|
| `CD_ENABLED` | `false` | Solo `true` durante una ventana de prueba autorizada |
| `AWS_REGION` | `eu-west-1` | Región del laboratorio |

> Los secretos de ejecución de la aplicación siguen en AWS Secrets Manager,
> como en el Hito 3. No se copian al repositorio ni a las variables de GitHub.
> OIDC evita almacenar claves AWS de larga duración; si se exigiera el uso
> literal de claves estáticas en GitHub Secrets, debe resolverse antes de
> crear usuarios IAM con claves. La confianza OIDC acepta el subject inmutable
> con IDs de propietario/repositorio que emite GitHub actualmente y el formato
> legacy; `CD_ENABLED` quedó en `false` al terminar la ventana.
>
> Los cuatro secrets anteriores son estables entre ventanas: el bucket usa un
> nombre determinista por cuenta (`crime-board-tfstate-815018697615`), los
> ARN de rol tienen nombres fijos y la clave de estado es constante. El CIDR
> del operador ya no es un secret: el job de auditoría lee
> `terraform output -raw allowed_ingress_cidr` del estado y lo pasa a
> `terraform plan`, así que no hay que actualizar secrets tras `lab-up`.

### Visibilidad de GHCR

CD ejecuta `docker compose pull` desde la EC2 sin un token persistente. Antes
de la demo, comprobar la visibilidad de los paquetes:

- **Recomendado:** hacer públicos los paquetes de `ghcr.io/mamarco13/crime-board/*`
  si se verifica que no contienen secretos. El repositorio ya es público.
- Si se mantienen privados, el despliegue fallará en `pull` hasta definir un
  método de autenticación aceptable; no guardar tokens en parámetros de SSM.

## 5. Ciclo de vida de AWS: por defecto apagado

### Encender y preparar una ventana

```powershell
# Requiere Terraform >= 1.10 y AWS CLI autenticado
.\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com
```

El script crea el backend si hace falta, pasa automáticamente
`terraform_state_bucket`, aplica el laboratorio y muestra los ARN de los roles
`github-audit` y `github-deploy`. Con esos valores se configuran los secrets
de GitHub.

1. Verificar con `lab-status.ps1` que el estado es ENCENDIDO y revisar el
   presupuesto.
2. Verificar que `terraform plan -detailed-exitcode` devuelve `0` usando el
   mismo backend y variables que el workflow.
3. Configurar los secrets/variables de la sección 4.
4. Activar `CD_ENABLED=true` solo mientras dure la demostración.
5. Realizar las pruebas de la sección 6.

### Apagar al terminar cada sesión

```powershell
.\infra\scripts\lab-down.ps1 -KeepBackend
```

> **Importante:** `-KeepBackend` destruye el laboratorio (EC2, EBS, VPC,
> secretos y roles OIDC) y conserva únicamente el bucket S3 del estado. No es
> un simple “detener instancia”: los datos del EBS se pierden. Conserva el
> backend con coste residual mínimo (~0,001 USD/mes) para no perder el estado
> de Terraform entre sesiones.

Desactivar `CD_ENABLED` antes de apagar. Confirmar que el script termina sin
recursos EC2/EBS/secretos/VPC pendientes.

### Apagado definitivo del hito

Cuando ya no se necesite el estado remoto ni se vaya a volver a encender:

```powershell
.\infra\scripts\lab-down.ps1
```

Esto destruye también el bucket S3 del backend y deja la cuenta a coste cero
(incluido el presupuesto gratuito `crime-board-lab`, que se mantiene como
red de seguridad).

## 6. Pruebas y evidencias

### Ya verificadas en local

- `pytest` de `services/rating-service`: 6 pruebas correctas (incluida purga
  interna y autorización).
- `pytest` de `services/user-service`: 7 pruebas correctas (purga de
  valoraciones/autoría y coordinación de borrado).
- `pytest` de `services/playground-engine-service`: 24 pruebas correctas.
- `pytest` de `services/progress-service`: 14 pruebas correctas.
- `pytest` de `services/level-management-service`: 21 pruebas correctas
  (incluida anonimización de autor).
- Total: **72 pruebas** en verde; Ruff sin errores.
- `terraform fmt` y `terraform validate` del entorno de laboratorio.
- `docker compose config` de `deploy/compose.prod.yaml` con variables de
  prueba y ausencia de `build:`.
- Construcción local de la imagen `frontend` con Nginx sin privilegios.

### Verificadas en AWS (27/12/2026)

Toda la evidencia está en [`docs/hito4/evidence/`](evidence/) y no contiene
secretos, `.env`, claves ni planes completos:

1. [`01-ci-cd-pipeline.txt`](evidence/01-ci-cd-pipeline.txt): CI en verde y
   CD disparado automáticamente en `main`, desplegando `sha-41ceaa8`.
2. [`02-reconciler-audit-drift.txt`](evidence/02-reconciler-audit-drift.txt):
   auditoría limpia con `exit 0`; deriva controlada en `Name` con
   `Plan: 0 to add, 1 to change, 0 to destroy`, `exit 2` y deploy bloqueado;
   reconciliación con `terraform apply` y `plan` posterior `0`.
3. [`03-deploy-verify.txt`](evidence/03-deploy-verify.txt): 8 contenedores
   sanos con tag `sha-41ceaa8`, proxy Nginx respondiendo y título de la SPA
   servido correctamente.
4. [`04-security-rgpd.txt`](evidence/04-security-rgpd.txt): OIDC y roles de
   mínimo privilegio, sin SSH ni key pair, EBS/S3 cifrados, Secrets Manager y
   región `eu-west-1`; nombres de secrets/variables de GitHub.
5. [`05-ghcr-images.txt`](evidence/05-ghcr-images.txt): las 8 imágenes
   inmutables `sha-41ceaa8` son accesibles públicamente en GHCR.
6. [`06-rgpd-live-delete.txt`](evidence/06-rgpd-live-delete.txt): alta,
   login, voto, borrado de cuenta y purga de la valoración comprobados en vivo.
7. [`07-teardown.txt`](evidence/07-teardown.txt): `lab-down.ps1` destruyó
   30 recursos del laboratorio y 7 del backend; verificación independiente sin
   EC2, EBS, snapshots, EIP, VPC, secretos, buckets ni IAM/OIDC; budget 1 USD
   con gasto real 0,0 USD y previsión 0,002 USD.
8. [`08-rollback-test.txt`](evidence/08-rollback-test.txt): prueba live del
   28/12/2026 en una segunda ventana. Con `sha-41ceaa8` como versión estable y
   `sha-b0f8344` como nuevo objetivo, un fallo controlado de healthcheck
   (frontend detenido tras el deploy) hizo fallar `verify` y el job
   `rollback` restauró el tag `sha-41ceaa8` con los 8 contenedores sanos,
   proxy operativo y teardown final sin recursos.
9. [`09-stable-secrets.txt`](evidence/09-stable-secrets.txt): bucket de estado
   determinista `crime-board-tfstate-815018697615`, lectura de
   `allowed_ingress_cidr` desde el estado de Terraform y CD en verde solo con
   los 4 secrets estables; `TF_VAR_ALLOWED_INGRESS_CIDR` eliminado. Teardown
   final sin recursos y budget 1 USD con gasto real 0,0 USD.

Ajustes de reproducibilidad detectados y corregidos durante la ventana:
`terraform_wrapper: false` en `setup-terraform` para preservar el código de
salida 2 de `terraform plan`, AMI fijada en la configuración del laboratorio
y `.gitattributes` con LF para `user_data.sh.tftpl`; así la auditoría no
produce cambios espurios entre Windows y el runner Linux.

## 7. Protección de `main` y flujo de PRs

- El trabajo se integra en la rama `feat/hito-4` mediante PRs entre ramas
  secundarias.
- **No se abre ni mergea ningún PR hacia `main` sin confirmación humana
  explícita.** No se activa auto-merge.
- En esta entrega el propietario autorizó explícitamente los PR de código y
  evidencias; tras la ventana, `CD_ENABLED` quedó en `false`.
- El PR de entrega de `entrega4.md` al repositorio de la asignatura es
  independiente y también espera confirmación humana.

## 8. Limitaciones conocidas

- Compose en una única EC2 sustituye contenedores; no proporciona rolling
  update sin interrupción ni alta disponibilidad.
- La capacidad de `t3.micro` debe medirse con el stack completo; cualquier
  cambio de instancia es un cambio de infraestructura revisado y aprobado,
  no una decisión automática de CD.
- El EBS del laboratorio no tiene snapshots automáticos; los datos de la demo
  son sintéticos y se destruyen en el apagado.
- El rollback se verificó en vivo el 28/12/2026 (ver
  [`evidence/08-rollback-test.txt`](evidence/08-rollback-test.txt)); requiere
  que exista un `previous-image-tag` anterior, por lo que en el primer
  despliegue sobre una instancia nueva no hay versión previa a la que volver.
  El archivo auxiliar `current-commit` puede conservar el último SHA
  solicitado tras un rollback; la referencia efectiva es `current-image-tag`
  y las imágenes de los contenedores.
- El laboratorio se destruyó al finalizar (incluido el backend S3): no queda
  ningún recurso facturable activo, aunque la facturación de AWS puede
  reflejarse con retraso.