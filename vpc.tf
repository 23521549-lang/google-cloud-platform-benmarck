resource "google_compute_network" "vpc" {
  name                    = "benchmark-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "subnet" {
  name          = "benchmark-subnet"
  ip_cidr_range = "10.10.0.0/24"
  region        = "asia-southeast1"
  network       = google_compute_network.vpc.id
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 1
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

