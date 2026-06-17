data "google_compute_image" "ubuntu_2404_pinned" {
  name    = "ubuntu-2404-noble-amd64-v20260418"
  project = "ubuntu-os-cloud"
}

resource "google_compute_firewall" "allow_ssh" {
  name    = "benchmark-allow-ssh"
  network = google_compute_network.vpc.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = [var.allowed_client_cidr]
  target_tags   = ["benchmark-vm"]
}

resource "google_compute_instance" "vm" {
  name         = "benchmark-vm-01"
  machine_type = "e2-micro"
  zone         = "asia-southeast1-a"
  tags         = ["benchmark-vm"]

  boot_disk {
    initialize_params {
      image = data.google_compute_image.ubuntu_2404_pinned.self_link
      size  = 20
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.subnet.id

    access_config {}
  }
}