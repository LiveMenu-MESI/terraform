
resource "google_storage_bucket" "livemenu_images" {
  name          = "${var.project_id}-livemenu-images"
  location      = upper(var.region)
  storage_class = "STANDARD"
  force_destroy = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 5
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  lifecycle_rule {
    condition {
      age        = 7
      with_state = "ANY"
      matches_prefix = ["tmp/"]
    }
    action {
      type = "Delete"
    }
  }

  cors {
    origin          = ["https://${var.domain_frontend}"]
    method          = ["GET", "HEAD"]
    response_header = ["Content-Type", "Cache-Control"]
    max_age_seconds = 3600
  }

  uniform_bucket_level_access = true

  # inherited: permite agregar allUsers como viewer para servir imágenes públicas
  public_access_prevention = "inherited"
}

# Imágenes del menú son públicas — cualquier cliente debe poder verlas
resource "google_storage_bucket_iam_member" "public_images_reader" {
  bucket = google_storage_bucket.livemenu_images.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}