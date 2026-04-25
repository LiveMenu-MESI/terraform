resource "google_service_account" "backend_sa" {
  account_id   = "livemenu-backend"
  display_name = "LiveMenu Backend SA"
  description  = "Acceso mínimo para el servicio Quarkus: Cloud SQL + GCS + Secret Manager"
}

resource "google_service_account" "frontend_sa" {
  account_id   = "livemenu-frontend"
  display_name = "LiveMenu Frontend SA"
  description  = "Sin permisos especiales (nginx estático)"
}

resource "google_service_account" "keycloak_sa" {
  account_id   = "livemenu-keycloak"
  display_name = "LiveMenu Keycloak SA"
  description  = "Acceso mínimo para Keycloak: Cloud SQL + Secret Manager"
}

resource "google_service_account" "cicd_sa" {
  account_id   = "livemenu-cicd"
  display_name = "LiveMenu CI/CD SA"
  description  = "SA para GitHub Actions: push a Artifact Registry + deploy a Cloud Run"
}

resource "google_secret_manager_secret_iam_member" "backend_secrets" {
  for_each  = toset([
    "livemenu-db-password",
    "oidc-client-secret",
    "keycloak-admin-client-secret",
    "keycloak-admin-password",
  ])
  secret_id = google_secret_manager_secret.livemenu_secrets[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.backend_sa.email}"
}

resource "google_storage_bucket_iam_member" "backend_gcs_admin" {
  bucket = google_storage_bucket.livemenu_images.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.backend_sa.email}"
}

resource "google_project_iam_member" "backend_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.backend_sa.email}"
}

resource "google_secret_manager_secret_iam_member" "keycloak_secrets" {
  for_each  = toset([
    "keycloak-db-password",
    "keycloak-admin-password",
    "oidc-client-secret",
    "keycloak-admin-client-secret",
  ])
  secret_id = google_secret_manager_secret.livemenu_secrets[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.keycloak_sa.email}"
}

resource "google_project_iam_member" "keycloak_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.keycloak_sa.email}"
}

resource "google_project_iam_member" "cicd_ar_writer" {
  project = var.project_id
  role    = "roles/artifactregistry.writer"
  member  = "serviceAccount:${google_service_account.cicd_sa.email}"
}

resource "google_project_iam_member" "cicd_run_developer" {
  project = var.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.cicd_sa.email}"
}

resource "google_project_iam_member" "cicd_sa_user" {
  project = var.project_id
  role    = "roles/iam.serviceAccountUser"
  member  = "serviceAccount:${google_service_account.cicd_sa.email}"
}

resource "google_iam_workload_identity_pool" "github_pool" {
  workload_identity_pool_id = "github-actions-pool"
  display_name              = "GitHub Actions Pool"
  description               = "Pool para autenticación de GitHub Actions en GCP"
  disabled                  = false
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "github_provider" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github_pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub OIDC Provider"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  attribute_mapping = {
    "google.subject"              = "assertion.sub"
    "attribute.actor"             = "assertion.actor"
    "attribute.repository"        = "assertion.repository"
    "attribute.repository_owner"  = "assertion.repository_owner"
    "attribute.ref"               = "assertion.ref"
  }

  attribute_condition = "attribute.repository_owner == '${var.github_owner}'"
}

resource "google_service_account_iam_member" "wif_backend_binding" {
  service_account_id = google_service_account.cicd_sa.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github_pool.name}/attribute.repository/${var.github_owner}/${var.github_repo_backend}"
}

resource "google_service_account_iam_member" "wif_frontend_binding" {
  service_account_id = google_service_account.cicd_sa.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github_pool.name}/attribute.repository/${var.github_owner}/${var.github_repo_frontend}"
}
