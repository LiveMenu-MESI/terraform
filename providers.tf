terraform {
  required_version = ">= 1.6"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.11"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }

  # Descomenta esto después de crear el bucket de estado:
  #   gsutil mb -l us-central1 gs://<project-id>-tf-state
  #   gsutil versioning set on gs://<project-id>-tf-state
  # backend "gcs" {
  #   bucket = "<project-id>-tf-state"
  #   prefix = "livemenu/prod"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
