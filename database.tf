resource "google_sql_database_instance" "livemenu_postgres" {
  name             = "livemenu-postgres"
  database_version = "POSTGRES_15"
  region           = var.region

  settings {
    tier              = var.db_tier
    availability_type = "REGIONAL"
    activation_policy = var.sleep_mode ? "NEVER" : "ALWAYS"

    backup_configuration {
      enabled                        = true
      start_time                     = "02:00"
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 15
        retention_unit   = "COUNT"
      }
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.livemenu_vpc.id
    }

    maintenance_window {
      day          = 7  # Domingo
      hour         = 3
      update_track = "stable"
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
  }

  deletion_protection = true

  depends_on = [
    google_service_networking_connection.private_vpc_connection,
    google_project_service.apis,
  ]
}

resource "google_sql_database" "livemenu_db" {
  name     = "livemenu"
  instance = google_sql_database_instance.livemenu_postgres.name
}

resource "google_sql_database" "keycloak_db" {
  name     = "keycloak"
  instance = google_sql_database_instance.livemenu_postgres.name
}

resource "google_sql_user" "postgres_admin" {
  name     = "postgres"
  instance = google_sql_database_instance.livemenu_postgres.name
  password = var.postgres_admin_password
}

resource "google_sql_user" "livemenu_user" {
  name     = "livemenu"
  instance = google_sql_database_instance.livemenu_postgres.name
  password = var.db_app_password
  depends_on = [google_sql_database.livemenu_db]
}

resource "google_sql_user" "keycloak_user" {
  name     = "keycloak"
  instance = google_sql_database_instance.livemenu_postgres.name
  password = var.db_keycloak_password
  depends_on = [google_sql_database.keycloak_db]
}
