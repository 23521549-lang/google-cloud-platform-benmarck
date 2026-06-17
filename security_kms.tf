# Bật API KMS (Yêu cầu thiết yếu để dùng dịch vụ mã hóa)
resource "google_project_service" "kms_api" {
  service            = "cloudkms.googleapis.com"
  disable_on_destroy = false
}

# Tạo KeyRing (Vòng chìa khóa)
resource "google_kms_key_ring" "my_keyring" {
  name       = "benchmark-keyring"
  location   = "asia-southeast1"
  depends_on = [google_project_service.kms_api]
}

# Mục 1.10: Ensure KMS Encryption Keys Are Rotated Within a Period of 90 Days
resource "google_kms_crypto_key" "my_crypto_key" {
  name     = "benchmark-crypto-key"
  key_ring = google_kms_key_ring.my_keyring.id

  # Cấu hình tự động xoay vòng khóa sau 90 ngày (90 ngày * 24h * 60m * 60s = 7776000s)
  rotation_period = "7776000s"

  lifecycle {
    prevent_destroy = false # Khóa mã hóa không thể xóa trực tiếp trên GCP, chỉ có thể Destroy version
  }
}
