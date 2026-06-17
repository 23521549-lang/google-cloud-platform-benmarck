# Mục 1.5: Ensure That Service Account Has No Admin Privileges
# Tạo Service Account với quyền hạn hạn chế (Least Privilege)
resource "google_service_account" "app_sa" {
  account_id   = "app-least-privilege-sa"
  display_name = "Application Service Account (Least Privilege)"
  description  = "Dùng cho ứng dụng, không có quyền Admin"
}

# Chỉ cấp quyền đọc Storage, tuyệt đối không cấp quyền roles/editor hay roles/owner
resource "google_project_iam_member" "sa_storage_viewer" {
  project = "project-3a51a40b-8c9e-4126-804"
  role    = "roles/storage.objectViewer"
  member  = "serviceAccount:${google_service_account.app_sa.email}"
}

# ==========================================
# Mục 1.4: Ensure That There Are Only GCP-Managed Service Account Keys
# LƯU Ý: Đoạn code này dùng Organization Policy để CHẶN việc tạo file key JSON.
# Code này sẽ BÁO LỖI nếu Project tạo từ Gmail cá nhân (không thuộc Organization).
# Hãy bỏ comment (uncomment) nếu chạy trên môi trường Doanh nghiệp (có Org).
# ==========================================
# resource "google_project_organization_policy" "disable_sa_key_creation" {
#   project    = "project-3a51a40b-8c9e-4126-804"
#   constraint = "constraints/iam.disableServiceAccountKeyCreation"
#
#   boolean_policy {
#     enforced = true
#   }
# }
