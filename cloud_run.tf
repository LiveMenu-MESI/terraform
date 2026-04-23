locals {
  db_private_ip = google_sql_database_instance.livemenu_postgres.private_ip_address
}

resource "google_cloud_run_v2_service" "keycloak" {
  name     = "livemenu-keycloak"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = google_service_account.keycloak_sa.email

    vpc_access {
      connector = google_vpc_access_connector.livemenu_connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    scaling {
      min_instance_count = var.sleep_mode ? 0 : 1
      max_instance_count = 3
    }

    containers {
      image = var.keycloak_image
      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "2"
          memory = "1Gi"
        }
        cpu_idle = var.sleep_mode ? true : false
      }

      env {
        name  = "KC_HOSTNAME"
        value = var.domain_keycloak
      }
      env {
        name  = "KC_HOSTNAME_STRICT"
        value = "false"
      }
      env {
        name  = "KC_HTTP_ENABLED"
        value = "true"
      }
      env {
        name  = "KC_PROXY_HEADERS"
        value = "xforwarded"
      }

      env {
        name  = "KC_DB"
        value = "postgres"
      }
      env {
        name  = "KC_DB_URL"
        value = "jdbc:postgresql://${local.db_private_ip}:5432/keycloak"
      }
      env {
        name  = "KC_DB_USERNAME"
        value = "keycloak"
      }
      env {
        name = "KC_DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["keycloak-db-password"].secret_id
            version = "latest"
          }
        }
      }

      env {
        name  = "KEYCLOAK_ADMIN"
        value = "admin"
      }
      env {
        name = "KEYCLOAK_ADMIN_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["keycloak-admin-password"].secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "OIDC_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["oidc-client-secret"].secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "KEYCLOAK_ADMIN_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["keycloak-admin-client-secret"].secret_id
            version = "latest"
          }
        }
      }

      # En Keycloak 26.x /health/ready solo existe en management port 9000 (HTTPS).
      # /realms/master retorna 200 en puerto 8080 cuando Keycloak está listo.
      liveness_probe {
        http_get {
          path = "/realms/master"
          port = 8080
        }
        initial_delay_seconds = 60
        period_seconds        = 15
        failure_threshold     = 5
      }

      startup_probe {
        http_get {
          path = "/realms/master"
          port = 8080
        }
        initial_delay_seconds = 30
        period_seconds        = 10
        failure_threshold     = 36  # 6 minutos de margen para que Keycloak arranque
      }
    }
  }

  depends_on = [
    google_sql_database_instance.livemenu_postgres,
    google_sql_user.keycloak_user,
    google_secret_manager_secret_version.livemenu_secrets_versions,
    google_vpc_access_connector.livemenu_connector,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "keycloak_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.keycloak.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service" "backend" {
  name     = "livemenu-backend"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = google_service_account.backend_sa.email

    vpc_access {
      connector = google_vpc_access_connector.livemenu_connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    scaling {
      min_instance_count = 0
      max_instance_count = 5
    }

    containers {
      image = var.backend_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "1Gi"
        }
        cpu_idle = true
        startup_cpu_boost = true
      }

      # Base de datos
      env {
        name  = "DB_URL"
        value = "jdbc:postgresql://${local.db_private_ip}:5432/livemenu"
      }
      env {
        name  = "DB_USER"
        value = "livemenu"
      }
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["livemenu-db-password"].secret_id
            version = "latest"
          }
        }
      }

      env {
        name  = "KEYCLOAK_URL"
        value = "https://${var.domain_keycloak}"
      }
      env {
        name  = "KEYCLOAK_REALM"
        value = "livemenu"
      }
      env {
        name = "OIDC_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["oidc-client-secret"].secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "KEYCLOAK_ADMIN_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["keycloak-admin-client-secret"].secret_id
            version = "latest"
          }
        }
      }
      env {
        name  = "KEYCLOAK_ADMIN"
        value = "admin"
      }
      env {
        name = "KEYCLOAK_ADMIN_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.livemenu_secrets["keycloak-admin-password"].secret_id
            version = "latest"
          }
        }
      }

      env {
        name  = "GCP_STORAGE_BUCKET_NAME"
        value = google_storage_bucket.livemenu_images.name
      }

      env {
        name  = "HTTPS_ENABLED"
        value = "false"
      }

      env {
        name  = "HIBERNATE_SCHEMA_STRATEGY"
        value = "update"
      }

      env {
        name  = "CORS_ORIGINS"
        value = "https://${var.domain_frontend},https://www.${var.domain_frontend}"
      }

      env {
        name  = "PUBLIC_BASE_URL"
        value = "https://${var.domain_api}"
      }

      liveness_probe {
        http_get {
          path = "/q/openapi"
          port = 8080
        }
        initial_delay_seconds = 20
        period_seconds        = 15
        failure_threshold     = 3
      }

      startup_probe {
        http_get {
          path = "/q/openapi"
          port = 8080
        }
        initial_delay_seconds = 10
        period_seconds        = 5
        failure_threshold     = 20
      }
    }
  }

  depends_on = [
    google_cloud_run_v2_service.keycloak,
    google_sql_database_instance.livemenu_postgres,
    google_sql_user.livemenu_user,
    google_secret_manager_secret_version.livemenu_secrets_versions,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "backend_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service" "frontend" {
  name     = "livemenu-frontend"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = google_service_account.frontend_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = 5
    }

    containers {
      image = var.frontend_image

      ports {
        container_port = 80
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      liveness_probe {
        http_get {
          path = "/"
          port = 80
        }
        initial_delay_seconds = 5
        period_seconds        = 10
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_cloud_run_v2_service_iam_member" "frontend_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.frontend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
