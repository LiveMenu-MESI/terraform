
resource "google_artifact_registry_repository" "livemenu_repo" {
  location      = var.region
  repository_id = "livemenu"
  description   = "Imágenes Docker del proyecto LiveMenu"
  format        = "DOCKER"

  cleanup_policies {
    id     = "keep-recent-images"
    action = "KEEP"

    most_recent_versions {
      keep_count = 10
    }
  }

  cleanup_policies {
    id     = "delete-old-untagged"
    action = "DELETE"

    condition {
      tag_state  = "UNTAGGED"
      older_than = "604800s"  # 7 días
    }
  }

  depends_on = [google_project_service.apis]
}
