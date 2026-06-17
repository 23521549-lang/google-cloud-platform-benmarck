#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Cloud Storage Buckets Have Uniform Bucket-Level Access Enabled
# Rule ID: 5.2 (Level 2)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 5.2 (UNIFORM BUCKET-LEVEL ACCESS) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching all Cloud Storage Buckets in the project..."

# Liệt kê danh sách tên các Bucket thuộc dự án (Dùng gcloud để tối ưu hóa)
BUCKET_LIST=$(gcloud storage buckets list --project="$PROJECT_ID" --format="value(name)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve Cloud Storage buckets list.${NC}"
    echo -e "Details: $BUCKET_LIST"
    exit 1
fi

if [ -z "$BUCKET_LIST" ]; then
    echo -e "${GREEN}[PASSED] No Cloud Storage buckets found in this project. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Scanning and automatically enforcing Uniform Access Control...\n"

# Sử dụng file tạm để đồng bộ trạng thái lỗi xuyên suốt luồng loop của Bash
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Duyệt qua từng Storage Bucket trong hệ thống
echo "$BUCKET_LIST" | while read -r BUCKET_NAME; do
    [ -z "$BUCKET_NAME" ] && continue

    BUCKET_URL="gs://${BUCKET_NAME}"
    echo -e "• Inspecting Bucket: ${YELLOW}$BUCKET_URL${NC}"

    # Lấy trạng thái cấu hình Uniform Bucket Level Access của Bucket
    # Lệnh trả về True nếu đã bật Uniform, và False nếu đang dùng Fine-grained (ACLs)
    UNIFORM_ENABLED=$(gcloud storage buckets describe "$BUCKET_URL" --format="value(updateMask.iamConfiguration.uniformBucketLevelAccess.enabled)" 2>/dev/null)

    if [ "$UNIFORM_ENABLED" == "True" ] || [ "$UNIFORM_ENABLED" == "true" ]; then
        echo -e "  ${GREEN}[OK] Uniform bucket-level access is already ENABLED.${NC}"
    else
        echo -e "  ${RED}[VIOLATION] Fine-grained access control (ACLs) is currently active.${NC}"
        echo -e "  ➔ [AUTO-FIXING] Enforcing Uniform Bucket-Level Access baseline parameters..."

        # Thực thi lệnh nâng cấp cấu hình của gcloud storage (Tương đương lệnh gsutil uniformbucketlevelaccess set on)
        # Log lỗi được để hiển thị tự nhiên để dễ dàng debug quyền IAM nếu thất bại
        gcloud storage buckets update "$BUCKET_URL" --uniform-bucket-level-access

        if [ $? -eq 0 ]; then
            echo -e "  ${GREEN}[SUCCESS] Uniform bucket-level access has been successfully enabled on $BUCKET_NAME!${NC}"
        else
            echo -e "  ${RED}[FAILED] Failed to update access control configuration for $BUCKET_NAME.${NC}"
            echo "1" > "$ERROR_FLAG_FILE" # Đánh dấu lỗi nếu gcloud update thất bại
        fi
    fi
    echo "--------------------------------------------------------------------------------"
done

# Đọc kết quả tổng hợp cuối cùng từ file tạm
FINAL_ERROR_STATUS=$(cat "$ERROR_FLAG_FILE")
rm -f "$ERROR_FLAG_FILE"

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ "$FINAL_ERROR_STATUS" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure Secure. All Cloud Storage buckets are enforced with Uniform Access Control.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Auto-fix completed but one or more buckets failed to enforce Uniform Access due to API or permission restrictions.${NC}"
    exit 1
fi