# Estado del despliegue — LiveMenu Entrega 2
Última actualización: 2026-04-23

## ✅ Infraestructura GCP (Terraform sincronizado — 0 drifts)

### Recursos base
- **Cloud SQL** PostgreSQL 15 — `livemenu-postgres` (db-g1-small, regional, PITR habilitado)
- **Artifact Registry** — `us-central1-docker.pkg.dev/livemenu-sec/livemenu`
- **VPC** + Serverless VPC Connector (`livemenu-connector`, e2-micro x2)
- **GCS Bucket** — `livemenu-sec-livemenu-images` (versioning, lifecycle rules, lectura pública)
- **Secret Manager** — 6 secretos con rotación a 30 días
- **Workload Identity Pool** — para CI/CD GitHub Actions
- **Load Balancer HTTPS** — IP `34.128.181.28`
- **Certificado SSL** — ACTIVE en los 3 dominios

### Servicios Cloud Run (todos activos)
| Servicio | Revisión | Estado |
|---|---|---|
| livemenu-frontend | 00001 | ✅ Running |
| livemenu-backend  | 00002-m47 | ✅ Running |
| livemenu-keycloak | 00008-hjp | ✅ Running |

### Dominios
| Dominio | Estado |
|---|---|
| https://livemenu.naing.co | ✅ Frontend carga |
| https://api.livemenu.naing.co | ✅ API responde |
| https://keycloak.livemenu.naing.co | ✅ Keycloak activo |

---

## ✅ Fixes aplicados (2026-04-23)

### 1. Keycloak — Admin Console 403
**Causa raíz:** `KC_PROXY=edge` deprecado en KC 26.x no propagaba `X-Forwarded-Proto`.

**Cambios:**
- `back-ms-auth/containers/keycloak/Dockerfile`
  - Agregado `ENV KC_PROXY_HEADERS=xforwarded` antes de `kc.sh build`
  - Agregado `--import-realm` en CMD
- `terraform/cloud_run.tf`
  - Reemplazado `KC_PROXY=edge` → `KC_PROXY_HEADERS=xforwarded`
- Imagen KC reconstruida y pusheada via Cloud Build
- DB Keycloak verificada: `redirect_uris`, `web_origins`, `root_url` correctos

### 2. Cloud Armor — Falsos positivos en OIDC y JSON

Se crearon políticas WAF separadas por servicio:

| Backend service | Política WAF | Reglas activas |
|---|---|---|
| livemenu-frontend-bs | `livemenu-waf` | XSS, SQLi, LFI, RFI, RCE, scanner, protocol, sessionfixation + rate limit |
| livemenu-keycloak-bs | `livemenu-keycloak-waf` | Solo rate limit (OIDC genera falsos positivos en todas las OWASP) |
| livemenu-api-bs | `livemenu-api-waf` | Solo rate limit (JSON + multipart generan falsos positivos) |

**Reglas removidas del api_waf y por qué:**
- `sqli-stable` — strings JSON con comillas dobles
- `rce-stable` — objetos JSON `{}` matchean template injection
- `lfi-stable` — multipart `filename=` matchea path traversal
- `rfi-stable` — campo multipart `name="file"` matchea CRS 931110
- `scannerdetection-stable` — POST con body `{}` matchea scanner probe
- `protocolattack-stable` — bodies JSON en general

**Cobertura de seguridad equivalente a nivel aplicación:**
- SQLi: Hibernate con queries parametrizadas
- LFI/RFI: validación en `ImageResource` (path traversal checks)
- XSS: Content-Security-Policy en el frontend
- Auth: JWT via Keycloak en todos los endpoints protegidos

### 3. Backend — GCS upload 500
**Causa raíz:** `StorageOptions.newBuilder().setCredentials(null)` usa `NoCredentials`
(acceso anónimo) en lugar de ADC del Cloud Run Service Account.

**Fix:** `back-ms-auth/src/main/java/cloudSecurity/service/storage/GCPStorageService.java`
- Solo llama `.setCredentials(credentials)` cuando el path explícito está configurado
- Sin path → no se llama setCredentials → el builder usa ADC automáticamente

Backend reconstruido via Cloud Build y redesplegado (revisión 00002-m47).

### 4. GCS Bucket — GET imágenes 403
**Causa raíz:** `public_access_prevention = "enforced"` bloqueaba todo acceso público.

**Fix:** `terraform/storage.tf`
- `public_access_prevention` → `"inherited"`
- Agregado `google_storage_bucket_iam_member.public_images_reader` → `allUsers` con `roles/storage.objectViewer`

Las imágenes del menú son públicas por diseño (cualquier cliente debe verlas).

---

## ✅ Flujo completo verificado

| Operación | Estado |
|---|---|
| `POST /api/v1/auth/register` | ✅ Crea usuario en Keycloak |
| `POST /api/v1/auth/login` | ✅ Devuelve JWT |
| `POST /api/v1/images/upload` | ✅ Sube al bucket GCS |
| `GET storage.googleapis.com/...` | ✅ Imagen pública accesible |
| Keycloak Admin Console | ✅ Login funciona |

---

## Configuración actual de servicios

### Keycloak (cloud_run.tf)
```
KC_HOSTNAME        = "keycloak.livemenu.naing.co"
KC_HOSTNAME_STRICT = "false"
KC_HTTP_ENABLED    = "true"
KC_PROXY_HEADERS   = "xforwarded"
```

### Keycloak realm livemenu
- User Profile: `firstName` y `lastName` eliminados (el backend no los envía)
- `directAccessGrantsEnabled = true` en cliente `livemenu-backend`
- `serviceAccountsEnabled = true` en cliente `backend-admin`

---

## Scripts útiles

```bash
# Apagar todo (ahorro de créditos)
bash sleep.sh

# Encender todo
bash wake.sh

# Ver logs de Keycloak
gcloud logging read "resource.labels.service_name=livemenu-keycloak" \
  --project=livemenu-sec --limit=20 --order=desc

# Ver logs del backend
gcloud logging read "resource.labels.service_name=livemenu-backend" \
  --project=livemenu-sec --limit=20 --order=desc

# Rebuild backend
gcloud builds submit back-ms-auth/ \
  --config=back-ms-auth/cloudbuild.yaml --project=livemenu-sec

# Rebuild Keycloak
gcloud builds submit back-ms-auth/containers/keycloak/ \
  --tag=us-central1-docker.pkg.dev/livemenu-sec/livemenu/keycloak:latest \
  --project=livemenu-sec

# Ejecutar fix DB Keycloak (si fuera necesario)
gcloud run jobs execute fix-keycloak-client \
  --region=us-central1 --project=livemenu-sec --wait
```

---

## Credenciales (en Secret Manager — NO commitear)
- Admin Keycloak: usuario `admin`, password en secret `keycloak-admin-password`
- DB: secretos `livemenu-db-password`, `keycloak-db-password`, `postgres-admin-password`
- OIDC: `oidc-client-secret`, `keycloak-admin-client-secret`
