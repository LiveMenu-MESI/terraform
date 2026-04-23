resource "google_pubsub_topic" "secret_rotation" {
  name       = "livemenu-secret-rotation"
  depends_on = [time_sleep.api_propagation]
}

resource "google_pubsub_subscription" "secret_rotation_sub" {
  name  = "livemenu-secret-rotation-sub"
  topic = google_pubsub_topic.secret_rotation.name

  message_retention_duration = "86400s"
  ack_deadline_seconds       = 60
  retain_acked_messages      = false
}

# Fuerza la creación del service agent de Secret Manager en GCP
resource "null_resource" "secretmanager_service_agent" {
  provisioner "local-exec" {
    command = "gcloud beta services identity create --service=secretmanager.googleapis.com --project=${data.google_project.project.project_id}"
  }
  depends_on = [time_sleep.api_propagation]
}

resource "time_sleep" "secretmanager_sa_propagation" {
  create_duration = "30s"
  depends_on      = [null_resource.secretmanager_service_agent]
}

resource "google_pubsub_topic_iam_member" "secretmanager_pubsub" {
  topic  = google_pubsub_topic.secret_rotation.name
  role   = "roles/pubsub.publisher"
  member = "serviceAccount:service-${data.google_project.project.number}@gcp-sa-secretmanager.iam.gserviceaccount.com"
  depends_on = [time_sleep.secretmanager_sa_propagation]
}

data "google_project" "project" {}

locals {
  secret_definitions = {
    "livemenu-db-password"           = var.db_app_password
    "keycloak-db-password"           = var.db_keycloak_password
    "postgres-admin-password"        = var.postgres_admin_password
    "keycloak-admin-password"        = var.keycloak_admin_password
    "oidc-client-secret"             = var.oidc_client_secret
    "keycloak-admin-client-secret"   = var.keycloak_admin_client_secret
  }
}

resource "google_secret_manager_secret" "livemenu_secrets" {
  for_each  = local.secret_definitions
  secret_id = each.key

  labels = {
    app         = "livemenu"
    environment = "prod"
    managed_by  = "terraform"
  }

  replication {
    auto {}
  }

  rotation {
    next_rotation_time = var.secret_first_rotation_time
    rotation_period    = "2592000s"  # 30 días en segundos
  }

  topics {
    name = google_pubsub_topic.secret_rotation.id
  }

  depends_on = [
    google_project_service.apis,
    google_pubsub_topic_iam_member.secretmanager_pubsub,
  ]
}

resource "google_secret_manager_secret_version" "livemenu_secrets_versions" {
  for_each    = local.secret_definitions
  secret      = google_secret_manager_secret.livemenu_secrets[each.key].id
  secret_data = each.value

  lifecycle {
    # Evitar que Terraform destruya versiones al rotar manualmente
    ignore_changes = [secret_data]
  }
}
