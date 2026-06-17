#!/bin/bash

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

echo "=== CIS 3.3.1.2: Kiểm tra tài khoản doanh nghiệp ==="
echo "Danh sách tất cả user trong dự án $PROJECT_ID:"
gcloud projects get-iam-policy $PROJECT_ID \
  --flatten="bindings[].members" \
  --format="table(bindings.members)" \
  --filter="bindings.members:user:*"

echo ""
read -p "Nhập email user cần xóa (ví dụ: user@gmail.com): " USER_EMAIL

echo "Các role mà $USER_EMAIL đang có:"
gcloud projects get-iam-policy $PROJECT_ID \
  --flatten="bindings[].members" \
  --format="table(bindings.role,bindings.members)" \
  --filter="bindings.members:user:$USER_EMAIL"

echo ""
read -p "Nhập role cần gỡ (ví dụ: roles/editor): " ROLE_NAME

echo "Đang gỡ $USER_EMAIL khỏi role $ROLE_NAME ..."
gcloud projects remove-iam-policy-binding $PROJECT_ID \
  --member="user:$USER_EMAIL" \
  --role="$ROLE_NAME"

echo "Hoàn tất. Kiểm tra lại IAM policy:"
gcloud projects get-iam-policy $PROJECT_ID \
  --flatten="bindings[].members" \
  --format="table(bindings.role,bindings.members)" \
  --filter="bindings.members:user:$USER_EMAIL"
