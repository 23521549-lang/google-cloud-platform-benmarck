#!/bin/bash

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

echo "=== CIS 3.3.2.2: Kiểm tra và khắc phục SSH Firewall Rules ==="

# Liệt kê tất cả firewall rules
FIREWALL_RULES=$(gcloud compute firewall-rules list --project=$PROJECT_ID --format="value(name)")

if [ -z "$FIREWALL_RULES" ]; then
  echo "Không tìm thấy firewall rule nào trong dự án $PROJECT_ID"
  exit 0
fi

for RULE in $FIREWALL_RULES; do
  echo ">>> Kiểm tra firewall rule: $RULE"
  gcloud compute firewall-rules describe $RULE --project=$PROJECT_ID --format="yaml(name, direction, allowed, sourceRanges)"

  PORTS=$(gcloud compute firewall-rules describe $RULE --project=$PROJECT_ID --format="value(allowed[].ports)")
  SOURCES=$(gcloud compute firewall-rules describe $RULE --project=$PROJECT_ID --format="value(sourceRanges)")

  if [[ "$PORTS" == *"22"* && "$SOURCES" == *"0.0.0.0/0"* ]]; then
    echo "⚠️  Phát hiện rule SSH mở toàn Internet: $RULE"
    echo "Đang cập nhật để hạn chế SSH chỉ từ mạng nội bộ (10.0.0.0/8)..."
    gcloud compute firewall-rules update $RULE \
      --source-ranges=10.0.0.0/8 \
      --project=$PROJECT_ID
  else
    echo "✅ Rule $RULE không vi phạm (ports=$PORTS, sources=$SOURCES)"
  fi

  echo ">>> Xác nhận lại cấu hình sau khắc phục:"
  gcloud compute firewall-rules describe $RULE --project=$PROJECT_ID --format="yaml(name, allowed, sourceRanges)"
done

echo "=== Hoàn tất kiểm tra và khắc phục ==="
