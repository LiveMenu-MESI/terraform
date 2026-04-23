# Despliegue en GCP — LiveMenu Entrega 2

Guía paso a paso para desplegar LiveMenu en Google Cloud Platform con Terraform.

## Pre-requisitos

```bash
# Instalar Terraform
winget install HashiCorp.Terraform

# Instalar gcloud CLI
winget install Google.CloudSDK

# Autenticarse en GCP
gcloud auth login
gcloud auth application-default login
```

## Paso 1 — Configurar variables

```bash
cd terraform/
cp terraform.tfvars.example terraform.tfvars
# Editar terraform.tfvars con los valores reales del proyecto
```

Variables mínimas a completar:
- `project_id` — ID del proyecto GCP
- `github_owner` — tu usuario de GitHub
- `github_repo_backend` / `github_repo_frontend`
- Los 6 secretos (passwords, client secrets)

## Paso 2 — Primer despliegue de infraestructura

```bash
cd terraform/

# Inicializar Terraform
terraform init

# Ver el plan
terraform plan

# Aplicar (tarda ~15-20 min por Cloud SQL + certificado SSL)
terraform apply
```

Al terminar, Terraform imprime los `outputs`. Copia:
- `load_balancer_ip` — la IP del LB
- `workload_identity_provider` — para GitHub Secrets
- `cicd_service_account` — para GitHub Secrets
- `artifact_registry_url` — URL base de las imágenes

## Paso 3 — Configurar DNS

Crea registros A en tu proveedor DNS apuntando `load_balancer_ip`:

```
livemenu.naing.co         →  <load_balancer_ip>
api.livemenu.naing.co     →  <load_balancer_ip>
keycloak.livemenu.naing.co →  <load_balancer_ip>
```

El certificado SSL se auto-provisiona tras la propagación DNS (~15-60 min).

## Paso 4 — Configurar GitHub Secrets

En cada repositorio (Settings → Secrets → Actions):

| Secret              | Valor                              |
|---------------------|------------------------------------|
| `GCP_PROJECT_ID`    | ID del proyecto GCP                |
| `GCP_REGION`        | `us-central1` (o tu región)        |
| `WIF_PROVIDER`      | output `workload_identity_provider`|
| `WIF_SERVICE_ACCOUNT`| output `cicd_service_account`     |
| `API_URL`           | `https://api.livemenu.naing.co`    |
| `FRONTEND_URL`      | `https://livemenu.naing.co`        |

## Paso 5 — Build y push inicial de imágenes

Antes del primer deploy, necesitas subir las imágenes al Artifact Registry manualmente
(luego el CI/CD lo hace automáticamente):

```bash
REGISTRY="us-central1-docker.pkg.dev/MI_PROYECTO/livemenu"

# Autenticarse en Artifact Registry
gcloud auth configure-docker us-central1-docker.pkg.dev

# Backend
cd back-ms-auth/
docker build -t $REGISTRY/backend:latest -f src/main/docker/Dockerfile.jvm.multi .
docker push $REGISTRY/backend:latest

# Frontend
cd ../LiveMenu-front/
docker build \
  --build-arg API_URL=https://api.livemenu.naing.co \
  --build-arg FRONTEND_URL=https://livemenu.naing.co \
  -t $REGISTRY/frontend:latest .
docker push $REGISTRY/frontend:latest

# Keycloak
cd ../back-ms-auth/containers/keycloak/
docker build -t $REGISTRY/keycloak:latest .
docker push $REGISTRY/keycloak:latest
```

## Paso 6 — Actualizar variables de imagen en tfvars y re-aplicar

```hcl
# terraform.tfvars
backend_image  = "us-central1-docker.pkg.dev/MI_PROYECTO/livemenu/backend:latest"
frontend_image = "us-central1-docker.pkg.dev/MI_PROYECTO/livemenu/frontend:latest"
keycloak_image = "us-central1-docker.pkg.dev/MI_PROYECTO/livemenu/keycloak:latest"
```

```bash
terraform apply
```

## Paso 7 — Verificar el despliegue

```bash
# Verificar servicios Cloud Run
gcloud run services list --region=us-central1

# Ver logs del backend
gcloud run services logs tail livemenu-backend --region=us-central1

# Health check del backend
curl https://api.livemenu.naing.co/q/health

# Health check de Keycloak
curl https://keycloak.livemenu.naing.co/health/ready
```

## RPO / RTO (documentación requerida)

### Objetivo de Punto de Recuperación (RPO)
- **Cloud SQL**: backups diarios automáticos a las 02:00 UTC + Point-in-Time Recovery (PITR) con logs de transacciones cada ~5 minutos.
- **RPO efectivo**: < 5 minutos para fallos en la base de datos.
- **GCS**: versionamiento de objetos activo → RPO = 0 para imágenes (versiones anteriores siempre disponibles).

### Objetivo de Tiempo de Recuperación (RTO)
- **Cloud Run**: Tolerancia a fallos automática (multi-instancia). Tiempo de recuperación ante caída de instancia: < 30 segundos (Cloud Run inicia nueva instancia).
- **Cloud SQL REGIONAL**: Failover automático a zona secundaria en < 60 segundos.
- **RTO global estimado**: < 2 minutos para el 99.9% de los fallos. Cumple el uptime del 99.9% exigido para el menú público.

## Rotación de Secretos

Los secretos tienen rotación configurada cada 30 días (< 40 días exigidos).
La notificación se publica en Pub/Sub topic `livemenu-secret-rotation`.

Para rotar manualmente un secreto:
```bash
# Ejemplo: rotar contraseña de la base de datos
gcloud secrets versions add livemenu-db-password --data-file=- <<< "nueva-password-segura"

# Reiniciar Cloud Run para que tome el nuevo valor
gcloud run services update livemenu-backend --region=us-central1 --no-traffic
gcloud run services update-traffic livemenu-backend --region=us-central1 --to-latest
```

## Cifrado

| Recurso             | Cifrado at-rest          | Cifrado in-transit        |
|---------------------|--------------------------|---------------------------|
| Cloud SQL           | AES-256 (Google-managed) | TLS obligatorio           |
| GCS                 | AES-256 (Google-managed) | HTTPS obligatorio         |
| Secret Manager      | AES-256 (Google-managed) | TLS obligatorio           |
| Cloud Run → LB      | N/A (managed)            | TLS 1.3 (Google Front End)|
| Usuario → LB        | N/A                      | HTTPS cert Google-managed |
