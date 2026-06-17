# ============================================================
# APIs
# ============================================================
resource "google_project_service" "logging_api" {
  service = "logging.googleapis.com"
}

resource "google_project_service" "monitoring_api" {
  service = "monitoring.googleapis.com"
}

# CIS 2.13 - Cloud Asset Inventory
resource "google_project_service" "asset_api" {
  service            = "cloudasset.googleapis.com"
  disable_on_destroy = false
}

# ============================================================
# Notification Channel — dùng chung cho tất cả alert bên dưới
# Thêm alert_email vào terraform.tfvars để nhận cảnh báo
# ============================================================
resource "google_monitoring_notification_channel" "email_alert" {
  display_name = "Security Alert Email"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }
  depends_on = [google_project_service.monitoring_api]
}

# ============================================================
# CIS 2.1 - Cloud Audit Logging
# Bật đủ 3 loại log cho toàn bộ dịch vụ — đây là nền tảng
# của mọi hoạt động giám sát và điều tra sự cố
# ============================================================
resource "google_project_iam_audit_config" "audit_logs" {
  project = "project-3a51a40b-8c9e-4126-804"
  service = "allServices"

  audit_log_config { log_type = "ADMIN_READ" }
  audit_log_config { log_type = "DATA_READ" }
  audit_log_config { log_type = "DATA_WRITE" }

  depends_on = [google_project_service.logging_api]
}

# ============================================================
# CIS 2.2 - Log Sink — xuất log ra Storage Bucket dài hạn
# ============================================================
resource "google_logging_project_sink" "log_sink" {
  name        = "benchmark-log-sink"
  destination = "storage.googleapis.com/${google_storage_bucket.storage.name}"

  filter = <<EOT
logName:"logs/cloudaudit.googleapis.com"
OR resource.type="gce_instance"
OR resource.type="cloudsql_database"
EOT

  unique_writer_identity = true

  depends_on = [
    google_project_service.logging_api,
    google_storage_bucket.storage
  ]
}

resource "google_storage_bucket_iam_member" "log_sink_writer" {
  bucket = google_storage_bucket.storage.name
  role   = "roles/storage.objectCreator"
  member = google_logging_project_sink.log_sink.writer_identity
}

# ============================================================
# CIS 2.3 - Retention Policy + Bucket Lock
# Đã cấu hình trong storage.tf — không cần khai báo lại ở đây
# ============================================================

# ============================================================
# CIS 2.4 - Alert: Project Ownership Changes
# Rủi ro cao nhất — ai đó thêm/bỏ role owner phải biết ngay
# ============================================================
resource "google_logging_metric" "project_ownership_changes" {
  name = "project_ownership_changes_metric"

  filter = <<EOT
protoPayload.serviceName="cloudresourcemanager.googleapis.com"
AND (
  (protoPayload.serviceData.policyDelta.bindingDeltas.action="ADD"
   AND protoPayload.serviceData.policyDelta.bindingDeltas.role="roles/owner")
  OR
  (protoPayload.serviceData.policyDelta.bindingDeltas.action="REMOVE"
   AND protoPayload.serviceData.policyDelta.bindingDeltas.role="roles/owner")
)
EOT

  depends_on = [google_project_service.logging_api]
}

resource "google_monitoring_alert_policy" "project_ownership_alert" {
  display_name = "Project Ownership Change Alert"
  combiner     = "OR"

  conditions {
    display_name = "Ownership change detected"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/project_ownership_changes_metric\" AND resource.type=\"global\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_RATE"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email_alert.name]
  enabled               = true

  depends_on = [
    google_project_service.monitoring_api,
    google_logging_metric.project_ownership_changes
  ]
}
