# RGPD y protección de datos — Hito 4

Este documento inventaría los datos personales tratados por Crime Board,
dónde residen y cómo se eliminan. No constituye una certificación jurídica:
describe las medidas técnicas implementadas y los límites del laboratorio.

## 1. Responsabilidad y región

- **Responsable del tratamiento:** el titular del proyecto y de la cuenta AWS
  del laboratorio.
- **Región de infraestructura:** AWS `eu-west-1` (Irlanda, Unión Europea) para
  EC2, EBS, el bucket S3 de estado y AWS Secrets Manager. La aplicación no
  despliega datos de usuarios en otras regiones.
- **Servicios externos:** GitHub aloja el código, GitHub Actions ejecuta
  CI/CD y GHCR almacena imágenes. No deben enviarse datos personales de
  usuarios de producción en issues, logs de Actions, artefactos ni capturas.
  Docker Hub/NGINX/PostgreSQL/Redis no reciben datos de usuarios: solo se
  descargan imágenes.

## 2. Inventario de datos

| Dato | Servicio / almacén | Finalidad | Ubicación |
|---|---|---|---|
| `user_id`, nombre de usuario, correo | User Service · PostgreSQL tabla `users` | Registro, autenticación y perfil | EBS cifrado en `eu-west-1` |
| Hash de contraseña | User Service · PostgreSQL | Verificación de acceso (no se guarda texto plano) | EBS cifrado en `eu-west-1` |
| JWT de sesión | Cliente/navegador; se verifica en servicios con `JWT_SECRET_KEY` | Mantener la sesión iniciada | Navegador; secreto en Secrets Manager |
| Progreso, libretas, sesiones, intentos y estadísticas | Progress Service · PostgreSQL | Funcionalidad del juego y perfil | EBS cifrado en `eu-west-1` |
| Valoraciones (`level_id`, `user_id`, estrellas, fecha) | Rating Service · PostgreSQL tabla `level_ratings` | Media y opiniones de niveles | EBS cifrado en `eu-west-1` |
| `creator_username` y contenido de niveles | Level Management Service · PostgreSQL | Autoría y catálogo comunitario | EBS cifrado en `eu-west-1` |
| Secretos de aplicación (BBDD, Redis, JWT, API interna) | AWS Secrets Manager | Configuración segura de contenedores | `eu-west-1` |
| Estado de Terraform | Bucket S3 privado, versionado y cifrado AES256 | Infraestructura como código | `eu-west-1` |
| Logs de contenedores | Docker `json-file` en el host | Diagnóstico operativo | EBS raíz de la EC2 en `eu-west-1` |

## 3. Base jurídica, finalidad y retención

- **Cuenta y correo:** necesarios para prestar el servicio solicitado
  (ejecución de la relación contractual o consentimiento, según el caso).
- **Progreso y valoraciones:** se generan por el uso del juego para ofrecer
  el perfil y el historial.
- **Contenido publicado:** se conserva como catálogo comunitario; al eliminar
  la cuenta se anonimiza la autoría en lugar de borrar el nivel.
- **Retención:** los datos se conservan mientras exista la cuenta. La cuenta
  puede eliminarse desde la propia aplicación; la eliminación se ejecuta de
  forma coordinada e inmediata en los servicios configurados.
- **Logs:** se limita el tamaño por contenedor (10 MB × 3 archivos por
  servicio) y se evita registrar nombres de usuario en User y Rating Service.
  Quedan identificadores pseudónimos en algunos eventos operativos (por
  ejemplo `user_id`), necesarios para diagnóstico y borrado; el
  operador debe tratarlos como datos personales.

## 4. Proceso de eliminación de cuenta

1. La persona autenticada llama a `DELETE /api/users/{user_id}` con su JWT.
2. User Service conserva la cuenta mientras coordina las purgas en servicios
   externos:
   - `DELETE /api/internal/progress/users/{user_id}` en Progress Service
     (protegido por `X-Internal-Api-Key`).
   - `DELETE /api/internal/ratings/users/{user_id}` en Rating Service
     (protegido por `X-Internal-Api-Key`); elimina todas las valoraciones de
     la cuenta y es idempotente.
   - `DELETE /api/internal/levels/creators?username=...` en Level Management
     Service (protegido por `X-Internal-Api-Key`); sustituye el nombre del
     creador por `Anónimo` y conserva el contenido comunitario.
3. Si un servicio configurado falla, User Service devuelve `503` y **no**
   elimina la cuenta, de modo que la operación puede reintentarse sin dejar
   datos huérfanos ni cuentas inexistentes con restos.
4. Si todas las purgas responden correctamente, se elimina la fila de la
   cuenta. Cualquier JWT posterior deja de ser válido porque User Service
   comprueba que la cuenta existe.
5. Repetir las purgas internas es seguro: devuelven conteos `0` si ya no hay
   datos que eliminar.

Verificación en vivo del 27/12/2026: alta, login y voto de una cuenta de prueba;
borrado con `DELETE /api/users/{user_id}` (204); login y `/api/users/me`
posteriores rechazados con 401; resumen de valoraciones restaurado al valor
anterior a la purga. Evidencia no sensible en
[`evidence/06-rgpd-live-delete.txt`](evidence/06-rgpd-live-delete.txt). La
región `eu-west-1`, el cifrado y la ausencia de SSH están en
[`evidence/04-security-rgpd.txt`](evidence/04-security-rgpd.txt).

### Variables necesarias en User Service

`PROGRESS_SERVICE_URL`, `RATING_SERVICE_URL` y
`LEVEL_MANAGEMENT_SERVICE_URL` deben estar configuradas en Compose para que
las purgas se ejecuten. En un entorno local sin URLs, la cuenta se elimina y
esas llamadas se omiten (comportamiento documentado de desarrollo).

### Limitaciones actuales

- No existe todavía exportación/portabilidad de datos ni un formulario
  separado para ejercer otros derechos (rectificación, oposición); deben
  solicitarse al responsable.
- No hay backups automáticos de la base de datos en el laboratorio; el EBS se
  destruye con `lab-down.ps1 -KeepBackend`, por lo que no quedan copias
  persistentes de datos de aplicación al apagar el entorno.
- El bucket de estado conserva versiones de Terraform; puede contener
  metadatos de infraestructura y secretos de aplicación cifrados. Está
  restringido por IAM y debe destruirse en el apagado definitivo.
- Los logs operativos de GitHub Actions/AWS no deben recibir datos de usuario;
  el borrado no intenta reescribir logs históricos de la plataforma.

## 5. Seguridad y responsabilidad compartida

| Responsabilidad | AWS | Proyecto |
|---|---|---|
| Instalaciones, red física e hipervisor | Sí | No |
| IAM, roles OIDC y mínimo privilegio | Base gestionada | Definición y revisión de políticas |
| Cifrado de EBS/S3 y Secret Manager | Base gestionada | Activarlo y no subir secretos al repo |
| Parches y configuración de contenedores | Imagen base | Dockerfiles y actualizaciones |
| Credenciales de aplicación y JWT | Cifrado en reposo | Gestión en Secrets Manager y rotación |
| Datos de usuarios y borrado | Almacenamiento | Endpoints internos y coordinación de borrado |
| Cumplimiento RGPD del tratamiento | Corresponsabilidad de servicios | Inventario, finalidades y derechos |

## 6. Medidas técnicas implementadas en Hito 4

- OIDC de GitHub para auditoría y despliegue, sin claves AWS de larga duración
  ni claves SSH; los roles tienen permisos separados y confianza limitada a
  `main`.
- Secretos de aplicación en Secrets Manager, no en Git ni en `user_data`.
- EBS cifrado y bucket de estado privado, versionado y cifrado.
- Endpoints internos protegidos por clave compartida y operaciones idempotentes.
- Reducción de nombres de usuario en logs de User y Rating Service.
- Documentación de la región UE y de los límites del laboratorio.
- Evidencias de residencia en UE, configuración segura y teardown en
  [`evidence/04-security-rgpd.txt`](evidence/04-security-rgpd.txt) y
  [`evidence/07-teardown.txt`](evidence/07-teardown.txt).