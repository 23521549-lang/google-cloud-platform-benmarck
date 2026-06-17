terraform {
  backend "gcs" {
    bucket = "tf-state-3a51a40b-8c9e-4126-804"
    prefix = "terraform/state"
  }
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project               = "project-3a51a40b-8c9e-4126-804"
  region                = "asia-southeast1"
  zone                  = "asia-southeast1-a"
  billing_project       = "project-3a51a40b-8c9e-4126-804"
  user_project_override = true
}
