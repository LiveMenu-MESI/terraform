
resource "google_compute_network" "livemenu_vpc" {
  name                    = "livemenu-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.apis]
}

resource "google_compute_subnetwork" "livemenu_subnet" {
  name          = "livemenu-subnet"
  ip_cidr_range = "10.0.0.0/24"
  region        = var.region
  network       = google_compute_network.livemenu_vpc.id

  private_ip_google_access = true
}

# Serverless VPC Access connector — permite que Cloud Run alcance la VPC privada
resource "google_vpc_access_connector" "livemenu_connector" {
  name          = "livemenu-connector"
  region        = var.region
  network       = google_compute_network.livemenu_vpc.name
  ip_cidr_range = "10.8.0.0/28"
  min_instances = 2
  max_instances = 3
  machine_type  = "e2-micro"
  depends_on    = [google_project_service.apis]
}

resource "google_compute_global_address" "private_ip_range" {
  name          = "livemenu-private-ip-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.livemenu_vpc.id
  depends_on    = [google_project_service.apis]
}

resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.livemenu_vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_range.name]
  depends_on              = [google_project_service.apis]
}

resource "google_compute_firewall" "allow_internal" {
  name    = "livemenu-allow-internal"
  network = google_compute_network.livemenu_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["5432", "8080", "8443"]
  }

  source_ranges = ["10.0.0.0/8"]
  target_tags   = ["livemenu-internal"]
}
