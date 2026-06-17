resource "google_storage_bucket" "storage" {
  name                        = var.storage_bucket_name
  location                    = "ASIA-SOUTHEAST1"
  force_destroy               = false
  uniform_bucket_level_access = true

  # CIS 2.3 - Retention Policy + Bucket Lock
  retention_policy {
    is_locked        = true
    retention_period = 2592000 # 30 ngày tính bằng giây
  }
}
