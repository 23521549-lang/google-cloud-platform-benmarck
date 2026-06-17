# Lịch sử thay đổi: Áp dụng CIS GCP Security Benchmarks

Tài liệu này ghi nhận lại các thiết lập bảo mật đã được thêm vào dự án thông qua Terraform, nhằm đáp ứng các tiêu chuẩn bảo mật của **CIS Google Cloud Platform Foundation Benchmark**.

## 1. Cấu hình IAM & Service Accounts (`security_iam.tf`)

- **Mục tiêu:** Quản lý quyền hạn và khóa (keys) của Service Account.
- **Chi tiết thay đổi:**
  - Tạo mới một Service Account (`app-least-privilege-sa`) chuyên dụng cho ứng dụng.
  - **Áp dụng tiêu chuẩn 1.5 (No Admin Privileges):** Thay vì cấp các quyền nguy hiểm như `roles/owner` hay `roles/editor`, Service Account này chỉ được cấp duy nhất quyền `roles/storage.objectViewer` (chỉ đọc Cloud Storage). Việc này tuân thủ nguyên tắc **Least Privilege (Đặc quyền tối thiểu)**.
  - **Giải quyết tiêu chuẩn 1.4 (No User-Managed Keys):** Code Terraform đã tuân thủ việc không tạo ra bất kỳ tài nguyên `google_service_account_key` nào. Để khóa chặt khả năng này ở cấp độ hệ thống, một đoạn code sử dụng `google_project_organization_policy` (với constraint `iam.disableServiceAccountKeyCreation`) đã được thêm vào nhưng được **comment lại** do hạn chế về môi trường thực hành (yêu cầu dự án phải nằm trong một Organization).

## 2. Cấu hình Key Management Service - KMS (`security_kms.tf`)

- **Mục tiêu:** Quản lý vòng đời của khóa mã hóa.
- **Chi tiết thay đổi:**
  - Kích hoạt API KMS (`cloudkms.googleapis.com`).
  - Tạo một KeyRing và một CryptoKey.
  - **Áp dụng tiêu chuẩn 1.10 (KMS Keys Rotation):** Khóa mã hóa được cấu hình thuộc tính `rotation_period = "7776000s"` (tương đương 90 ngày). Điều này đảm bảo hệ thống GCP sẽ tự động sinh ra một phiên bản khóa mới (key version) cứ sau mỗi 90 ngày, giúp giảm thiểu rủi ro nếu khóa bị lộ.

## 3. Cấu hình API Keys (`security_apikey.tf`)

- **Mục tiêu:** Giới hạn rủi ro bị lạm dụng API Key.
- **Chi tiết thay đổi:**
  - Kích hoạt dịch vụ API Keys.
  - Tạo một API Key mới dành cho ứng dụng (`restricted-app-key`).
  - **Áp dụng tiêu chuẩn 1.14 (API Key Restrictions):** API Key này được gắn một block `restrictions.api_targets`. Nó bị khóa chặt, chỉ cho phép thực hiện gọi đến đúng một dịch vụ duy nhất (trong ví dụ này là `translate.googleapis.com`). Nếu ai đó đánh cắp được API Key này và cố gắng gọi các dịch vụ khác (như Compute Engine hay Storage), yêu cầu sẽ bị từ chối ngay lập tức.

## 4. Cấu hình State, Mạng & Tự động hóa đánh giá (`provider.tf`, `vpc.tf`, `scripts/`)

- **Mục tiêu:** Tối ưu hóa cộng tác nhóm, sửa lỗi hạn ngạch (quota) và tự động hóa kiểm tra bảo mật theo chuẩn CIS Network.
- **Chi tiết thay đổi:**
  - **Remote State (GCS Backend):** Chuyển file trạng thái (state) từ máy local lên Cloud Storage. Việc này cho phép nhiều người cùng tham gia quản lý hạ tầng mà vẫn đảm bảo tính đồng bộ và an toàn (State Locking).
  - **Khắc phục lỗi Quota Project:** Bổ sung cấu hình `billing_project` và `user_project_override` trong Provider Google. Việc này giải quyết triệt để lỗi 403 khi khởi tạo API Keys bằng thông tin xác thực cá nhân (ADC).
  - **Áp dụng tiêu chuẩn 3.8 (VPC Flow Logs):** Đã cấu hình khối `log_config` cho các Subnet trong `vpc.tf`. Việc bật Flow Logs giúp ghi lại toàn bộ lưu lượng IP đến và đi từ giao diện mạng, phục vụ cho việc kiểm tra bảo mật và xử lý sự cố.
  - **Tự động hóa đánh giá (CIS Assessment Script):** Phát triển script `scripts/cis_benchmark_check.sh` sử dụng `gcloud` để tự động hóa việc đánh giá các tiêu chuẩn quan trọng:
    - **3.1 (Default Network):** Xác nhận mạng mặc định không tồn tại.
    - **3.3 (DNSSEC):** Xác nhận các vùng Cloud DNS đã được bảo mật.
    - **3.6 (SSH Restriction):** Đảm bảo firewall không mở cổng 22 cho toàn internet.
    - **3.8 (VPC Flow Logs):** Kiểm tra trạng thái bật log của các subnet.
    - **4.1 (VM Service Account):** Đảm bảo các máy ảo (Compute Instances) không sử dụng Default Service Account để hạn chế quyền Editor mặc định.
    - **4.2 (VM Full Access Scope):** Đảm bảo các máy ảo không được cấu hình với scope "Allow full access to all Cloud APIs" khi sử dụng Default Service Account, tuân thủ nguyên tắc đặc quyền tối thiểu.
  - **Tối ưu hóa script:** Sử dụng cơ chế lọc dữ liệu local (`grep`/`awk`) hoặc gcloud filters để kiểm tra cấu hình tài nguyên một cách chính xác.
