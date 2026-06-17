# Bật API Keys Service
resource "google_project_service" "apikeys_api" {
  service            = "apikeys.googleapis.com"
  disable_on_destroy = false
}

# Bật một API ví dụ để minh họa việc giới hạn quyền (VD: Translate API)
resource "google_project_service" "translate_api" {
  service            = "translate.googleapis.com"
  disable_on_destroy = false
}

# Mục 1.14: Ensure API Keys Are Restricted To Only APIs That Application Needs Access
resource "google_apikeys_key" "restricted_api_key" {
  name         = "restricted-app-key"
  display_name = "API Key bị giới hạn (Restricted)"
  project      = "project-3a51a40b-8c9e-4126-804"

  restrictions {
    api_targets {
      # Giới hạn API Key này chỉ được phép gọi Cloud Translation API, chặn các dịch vụ khác
      service = "translate.googleapis.com"
    }
  }

  depends_on = [
    google_project_service.apikeys_api,
    google_project_service.translate_api
  ]
}
