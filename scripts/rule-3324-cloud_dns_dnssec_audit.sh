#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That DNSSEC Is Enabled for Cloud DNS (Automated)
# Rule ID: 3.3.2.4
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 3.3.2.4 (CLOUD DNS DNSSEC) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching Cloud DNS Managed Zones from Google Cloud CLI..."

# Lấy dữ liệu danh sách các Zone dạng CSV (Tên, Tầm nhìn, Trạng thái DNSSEC)
# Sử dụng cấu trúc gcloud gốc giúp loại bỏ hoàn toàn sự phụ thuộc vào 'jq'
ZONES_DATA=$(gcloud dns managed-zones list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, visibility, dnssecConfig.state)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve Cloud DNS managed zones from the project.${NC}"
    echo -e "Google API Error details: $ZONES_DATA"
    exit 1
fi

# Nếu dự án không có bất kỳ DNS Zone nào
if [ -z "$ZONES_DATA" ]; then
    echo -e "${GREEN}[PASSED] No Cloud DNS Managed Zones found in this project. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Scanning and automatically fixing non-compliant Public DNS Zones...\n"

# Sử dụng file tạm để đồng bộ trạng thái lỗi xuyên suốt vòng lặp dữ liệu của Bash
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Duyệt qua từng DNS Zone trong hệ thống
echo "$ZONES_DATA" | while IFS=, read -r ZONE_NAME VISIBILITY DNSSEC_STATE; do
    [ -z "$ZONE_NAME" ] && continue

    echo -e "• DNS Zone: ${YELLOW}$ZONE_NAME${NC} | Visibility: $VISIBILITY"

    # Miễn trừ logic: Chỉ các Public Zone mới cần cấu hình DNSSEC bảo mật chống giả mạo
    if [ "$VISIBILITY" == "private" ]; then
        echo -e "  ${GREEN}[EXEMPTED] Private DNS zones do not require or support DNSSEC configuration.${NC}"
        continue
    fi

    # Kiểm tra xem trạng thái DNSSEC có phải là "on" hay không
    if [ "$DNSSEC_STATE" == "on" ] || [ "$DNSSEC_STATE" == "ON" ]; then
        echo -e "  ${GREEN}[OK] Fully Compliant. DNSSEC is successfully activated.${NC}"
    else
        echo -e "  ${RED}[VIOLATION] DNSSEC is currently DISABLED or MISCONFIGURED (State: '$DNSSEC_STATE').${NC}"
        echo -e "  ➔ [AUTO-FIXING] Enabling DNSSEC security extensions for zone '$ZONE_NAME'..."

        # Thực thi lệnh nâng cấp gcloud chính xác để kích hoạt DNSSEC trực tiếp
        # Gỡ bỏ hoàn toàn việc ẩn log lỗi (&>/dev/null) để bạn kiểm soát quyền IAM nếu lỗi
        gcloud dns managed-zones update "$ZONE_NAME" \
            --dnssec-state=on \
            --project="$PROJECT_ID" \
            -q

        if [ $? -eq 0 ]; then
            echo -e "  ${GREEN}[SUCCESS] DNSSEC has been successfully enabled and is now compliant!${NC}"
        else
            echo -e "  ${RED}[FAILED] Failed to update configuration for DNS Zone: $ZONE_NAME.${NC}"
            echo "1" > "$ERROR_FLAG_FILE" # Ghi nhận lỗi nếu lệnh bị từ chối
        fi
    fi
    echo "--------------------------------------------------------------------------------"
done

# Đọc kết quả tổng kết cuối cùng
FINAL_ERROR_STATUS=$(cat "$ERROR_FLAG_FILE")
rm -f "$ERROR_FLAG_FILE"

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ "$FINAL_ERROR_STATUS" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure is clean. All public DNS zones are protected by DNSSEC signatures.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Auto-fix completed but one or more public zones failed to update due to API or permission restrictions.${NC}"
    exit 1
fi