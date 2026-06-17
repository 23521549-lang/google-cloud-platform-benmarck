#!/bin/bash

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

echo "=== CIS 3.3.1.1: Kiểm tra và khắc phục SSL Policy ==="

# Liệt kê tất cả SSL policies
SSL_POLICIES=$(gcloud compute ssl-policies list --project=$PROJECT_ID --format="value(name)")

if [ -z "$SSL_POLICIES" ]; then
  echo "Không tìm thấy SSL Policy nào trong dự án $PROJECT_ID"
  exit 0
fi

for POLICY in $SSL_POLICIES; do
  echo ">>> Kiểm tra SSL Policy: $POLICY"
  gcloud compute ssl-policies describe $POLICY --project=$PROJECT_ID --format="yaml(minTlsVersion, profile, customFeatures)"

  PROFILE=$(gcloud compute ssl-policies describe $POLICY --project=$PROJECT_ID --format="value(profile)")
  MIN_TLS=$(gcloud compute ssl-policies describe $POLICY --project=$PROJECT_ID --format="value(minTlsVersion)")

  if [[ "$PROFILE" == "COMPATIBLE" || "$MIN_TLS" == "TLS_1_0" || "$MIN_TLS" == "TLS_1_1" ]]; then
    echo "⚠️  Phát hiện SSL Policy yếu: $POLICY"
    echo "Đang cập nhật sang profile MODERN và TLS 1.2..."
    gcloud compute ssl-policies update $POLICY \
      --profile=MODERN \
      --min-tls-version=1.2 \
      --project=$PROJECT_ID
  else
    echo "✅ SSL Policy $POLICY đã an toàn (profile=$PROFILE, minTLS=$MIN_TLS)"
  fi

  echo ">>> Xác nhận lại cấu hình sau khắc phục:"
  gcloud compute ssl-policies describe $POLICY --project=$PROJECT_ID --format="yaml(name, minTlsVersion, profile, customFeatures)"
done

echo "=== Hoàn tất kiểm tra và khắc phục ==="
