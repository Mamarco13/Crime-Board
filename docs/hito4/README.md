# Hito 4 — Despliegue Continuo, Reconciliación Automatizada y Seguridad

> **Estado:** implementación preparada y validada en local sobre la rama de integración `feat/hito-4`. Las pruebas con infraestructura AWS real y las capturas del pipeline en GitHub quedan **pendientes de una ventana de laboratorio aprobada**; no se ha dejado ningún recurso cloud encendido.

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

| Issue | Implementación | Evidencia local | Evidencia cloud |
|---|---|---|---|
| [#31](https://github.com/Mamarco13/Crime-Board/issues/31) Ciclo de vida y coste | `lab-up.ps1` pasa el bucket y muestra ARN; `cd.yml` no aprovisiona; documentación de `-KeepBackend` | Scripts revisados y sintaxis PowerShell validada | Pendiente de ventana aprobada |
| [#32](https://github.com/Mamarco13/Crime-Board/issues/32) Imágenes inmutables | Matriz CI con contexto/Dockerfile explícitos; `frontend/Dockerfile`; validación sin `build:` | Build local de la imagen frontend correcto | Pendiente de ejecución CI con push a `main` |
| [#33](https://github.com/Mamarco13/Crime-Board/issues/33) Compose de producción | `deploy/compose.prod.yaml`, `config.js`/`config.prod.js`, Nginx, subdirectorios EBS en `user_data.sh.tftpl` | `docker compose config` válido con variables de entorno | Pendiente de demo en EC2 |
| [#34](https://github.com/Mamarco13/Crime-Board/issues/34) OIDC y mínimo privilegio | Módulo `github_actions` con roles audit/deploy separados y confianza limitada a `repo:Mamarco13/Crime-Board:ref:refs/heads/main` | `terraform fmt` y `terraform validate` correctos | Pendiente de `lab-up` y captura de roles |
| [#35](https://github.com/Mamarco13/Crime-Board/issues/35) Auditoría Reconciler | Job `audit`: `terraform plan -detailed-exitcode`; exit 0 sigue, 1 falla, 2 bloquea | Workflow validado sintácticamente | Pendiente de ejecución y prueba de deriva |
| [#36](https://github.com/Mamarco13/Crime-Board/issues/36) Deploy SSM/verify/rollback | Jobs `deploy`, `verify`, `rollback` con polling SSM y tags en la instancia | Workflow validado sintácticamente | Pendiente de ejecución real |
| [#37](https://github.com/Mamarco13/Crime-Board/issues/37) Borrado RGPD | Purga de valoraciones, anonimización de autoría y coordinación en User Service; logs sin nombres | Pruebas de rating (6), user (7) y level (21) en verde | Prueba manual de borrado en la demo |
| [#38](https://github.com/Mamarco13/Crime-Board/issues/38) Documentación y apagado | Este README, `rgpd.md`, README principal e `infra/README.md` | Revisión de enlaces y comandos | Evidencias pendientes de adjuntar |

## 4. Secrets y variables de GitHub

Configurar en `Mamarco13/Crime-Board` → Settings → Secrets and variables → Actions.

**Repository secrets** (valores fuera del repositorio):

| Secret | Uso |
|---|---|
| `AWS_AUDIT_ROLE_ARN` | ARN que imprime `lab-up.ps1` como `Audit ARN` |
| `AWS_DEPLOY_ROLE_ARN` | ARN que imprime `lab-up.ps1` como `Deploy ARN` |
| `TF_STATE_BUCKET` | Bucket S3 del estado remoto (el mismo de `backend.hcl`) |
| `TF_STATE_KEY` | Clave del estado, por ejemplo `hito3/lab/terraform.tfstate` |
| `TF_VAR_ALLOWED_INGRESS_CIDR` | CIDR del operador `/32` con el que se aplicó el laboratorio |

**Repository variables:**

| Variable | Valor inicial | Descripción |
|---|---|---|
| `CD_ENABLED` | `false` | Solo `true` durante una ventana de prueba autorizada |
| `AWS_REGION` | `eu-west-1` | Región del laboratorio |

> Los secretos de ejecución de la aplicación siguen en AWS Secrets Manager,
> como en el Hito 3. No se copian al repositorio ni a las variables de GitHub.
> OIDC evita almacenar claves AWS de larga duración; si se exigiera el uso
> literal de claves estáticas en GitHub Secrets, debe resolverse antes de
> crear usuarios IAM con claves.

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
- `pytest` de `services/level-management-service`: 21 pruebas correctas
  (incluida anonimización de autor).
- `terraform fmt` y `terraform validate` del entorno de laboratorio.
- `docker compose config` de `deploy/compose.prod.yaml` con variables de
  prueba y ausencia de `build:`.
- Construcción local de la imagen `frontend` con Nginx sin privilegios.

### Pendientes de ventana AWS aprobada

Guardar cada resultado en `docs/hito4/evidence/` sin incluir secretos, `.env`,
claves ni planes Terraform completos:

1. Captura de CI verde y CD disparado automáticamente tras un merge a `main`
   con `CD_ENABLED=true`.
2. Salida del job `audit` con código `0`.
3. Deriva controlada: modificar una etiqueta reversible de un recurso, ver que
   `audit` devuelve `2` y bloquea `deploy`; reconciliar con
   `terraform apply` (operación humana) y repetir hasta obtener `0`.
4. Captura del job `deploy` y `verify` con el tag `sha-<7>` activo.
5. Prueba de rollback controlada y evidencia del tag restaurado.
6. Persistencia: reiniciar contenedores y comprobar que PostgreSQL conserva
   los datos en `/srv/opencrime-data/postgres`.
7. Prueba de borrado de cuenta verificando progreso, valoraciones y autoría
   anonimizada.
8. Políticas IAM/OIDC y salida de `lab-down.ps1 -KeepBackend`.
9. Estado del presupuesto y ausencia de recursos facturables.

## 7. Protección de `main` y flujo de PRs

- El trabajo se integra en la rama `feat/hito-4` mediante PRs entre ramas
  secundarias.
- **No se abre ni mergea ningún PR hacia `main` sin confirmación humana
  explícita.** No se activa auto-merge.
- Mientras el PR hacia `main` esté pendiente, `CD_ENABLED` debe permanecer en
  `false` salvo que la persona autoricen una ventana concreta.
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
- La prueba real de drift, despliegue y rollback en AWS está pendiente hasta
  disponer de una ventana aprobada que evite costes innecesarios.