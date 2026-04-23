variable "project_id" {
  description = "ID del proyecto de GCP"
  type        = string
}

variable "region" {
  description = "Región de GCP para todos los recursos"
  type        = string
  default     = "us-central1"
}

variable "domain_frontend" {
  description = "Dominio del frontend"
  type        = string
}

variable "domain_api" {
  description = "Dominio del API backend"
  type        = string
}

variable "domain_keycloak" {
  description = "Dominio de Keycloak"
  type        = string
}

variable "backend_image" {
  description = "Imagen Docker del backend en Artifact Registry"
  type        = string
  default     = "us-central1-docker.pkg.dev/livemenu-sec/livemenu/backend:latest"
}

variable "frontend_image" {
  description = "Imagen Docker del frontend en Artifact Registry"
  type        = string
  default     = "us-central1-docker.pkg.dev/livemenu-sec/livemenu/frontend:latest"
}

variable "keycloak_image" {
  description = "Imagen Docker de Keycloak en Artifact Registry"
  type        = string
  default     = "us-central1-docker.pkg.dev/livemenu-sec/livemenu/keycloak:latest"
}

variable "github_owner" {
  description = "Propietario del repo en GitH"
  type        = string
}

variable "github_repo_backend" {
  description = "Nombre del repo del backend en GitHub"
  type        = string
}

variable "github_repo_frontend" {
  description = "Nombre del repo del frontend en GitHub"
  type        = string
}

variable "db_tier" {
  description = "Tier de Cloud SQL"
  type        = string
  default     = "db-g1-small"
}

variable "postgres_admin_password" {
  description = "Contraseña del usuario administrador de PostgreSQL"
  type        = string
  sensitive   = true
}

variable "db_app_password" {
  description = "Contraseña del usuario 'livemenu' en PostgreSQL"
  type        = string
  sensitive   = true
}

variable "db_keycloak_password" {
  description = "Contraseña del usuario 'keycloak' en PostgreSQL"
  type        = string
  sensitive   = true
}

variable "keycloak_admin_password" {
  description = "Contraseña del administrador de Keycloak (consola admin)"
  type        = string
  sensitive   = true
}

variable "oidc_client_secret" {
  description = "Secreto del cliente OIDC"
  type        = string
  sensitive   = true
}

variable "keycloak_admin_client_secret" {
  description = "Secreto del cliente admin de Keycloak"
  type        = string
  sensitive   = true
}

# --- Modo sleep (ahorro de créditos) ---
variable "sleep_mode" {
  description = "Si true, detiene Cloud SQL y escala Cloud Run a 0 para minimizar costos"
  type        = bool
  default     = false
}

# --- Rotación de secretos ---
variable "secret_first_rotation_time" {
  description = "Fecha ISO 8601 de la primera rotación de secretos."
  type        = string
  default     = "2026-05-22T00:00:00Z"
}
