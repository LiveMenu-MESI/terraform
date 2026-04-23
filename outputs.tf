output "load_balancer_ip" {
  description = "IP del Load Balancer"
  value       = google_compute_global_address.livemenu_ip.address
}

output "artifact_registry_url" {
  description = "URL base del Artifact Registry para las imágenes Docker"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/livemenu"
}

output "backend_cloud_run_url" {
  description = "URL interna del servicio Cloud Run del backend"
  value       = google_cloud_run_v2_service.backend.uri
}

output "frontend_cloud_run_url" {
  description = "URL interna del servicio Cloud Run del frontend"
  value       = google_cloud_run_v2_service.frontend.uri
}

output "keycloak_cloud_run_url" {
  description = "URL interna del servicio Cloud Run de Keycloak"
  value       = google_cloud_run_v2_service.keycloak.uri
}

output "cloud_sql_connection_name" {
  description = "Connection name de Cloud SQL"
  value       = google_sql_database_instance.livemenu_postgres.connection_name
}

output "cloud_sql_private_ip" {
  description = "IP privada de Cloud SQL"
  value       = google_sql_database_instance.livemenu_postgres.private_ip_address
  sensitive   = true
}

output "gcs_bucket_name" {
  description = "Nombre del bucket de imágenes en GCS"
  value       = google_storage_bucket.livemenu_images.name
}

output "workload_identity_provider" {
  description = "Proveedor de Workload Identity"
  value       = google_iam_workload_identity_pool_provider.github_provider.name
}

output "cicd_service_account" {
  description = "Email del SA de CI/CD"
  value       = google_service_account.cicd_sa.email
}

output "dns_instructions" {
  description = "Configuración DNS requerida"
  value = <<-EOT
    Configura los siguientes registros DNS apuntando a: ${google_compute_global_address.livemenu_ip.address}

    ${var.domain_frontend}          A  ${google_compute_global_address.livemenu_ip.address}
    www.${var.domain_frontend}      A  ${google_compute_global_address.livemenu_ip.address}
    ${var.domain_api}               A  ${google_compute_global_address.livemenu_ip.address}
    ${var.domain_keycloak}          A  ${google_compute_global_address.livemenu_ip.address}

    El certificado SSL se provisionará automáticamente (puede tardar hasta 60 minutos).
  EOT
}
