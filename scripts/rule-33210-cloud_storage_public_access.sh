#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Cloud Storage Bucket Is Not Anonymously or Publicly Accessible
# Rule ID: 5.1
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 5.1 (CLOUD STORAGE PUBLIC ACCESS CONTROL) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching all Cloud Storage Buckets in the project..."

# Liệt kê danh sách tên các Bucket thuộc dự án (Dùng gcloud storage để tối ưu tốc độ hơn gsutil)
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

echo -e "Step 2: Auditing IAM Policies for public exposure...\n"

# Sử dụng file tạm để đồng bộ trạng thái lỗi xuyên suốt luồng loop của Bash
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Duyệt qua từng Storage Bucket trong hệ thống
echo "$BUCKET_LIST" | while read -r BUCKET_NAME; do
    [ -z "$BUCKET_NAME" ] && continue

    # Chuyển định dạng về dạng URL gs://
    BUCKET_URL="gs://${BUCKET_NAME}"
    echo -e "• Inspecting Bucket: ${YELLOW}$BUCKET_URL${NC}"

    # Lấy thông tin IAM policy của Bucket dưới dạng CSV phẳng (Flat Format) để xử lý trực tiếp không cần 'jq'
    # Phép truy vấn lấy ra danh sách các Member được gán quyền trên Bucket
    IAM_MEMBERS=$(gcloud storage buckets get-iam-policy "$BUCKET_URL" --format="csv[no-heading](bindings.members[])" 2>/dev/null)

    HAS_PUBLIC_USER=0
    HAS_ALL_USERS=0
    HAS_AUTH_USERS=0

    # Kiểm tra xem có chứa thực thể public vi phạm luật CIS không
    if echo "$IAM_MEMBERS" | grep -q "allUsers"; then
        HAS_PUBLIC_USER=1
        HAS_ALL_USERS=1
    fi
    if echo "$IAM_MEMBERS" | grep -q "allAuthenticatedUsers"; then
        HAS_PUBLIC_USER=1
        HAS_AUTH_USERS=1
    fi

    if [ $HAS_PUBLIC_USER -eq 1 ]; then
        echo -e "  ${RED}[VIOLATION] Bucket is PUBLICLY EXPOSED!${NC}"
        [ $HAS_ALL_USERS -eq 1 ] && echo -e "    -> Found entity: ${RED}allUsers${NC} (Anonymous Internet Access)"
        [ $HAS_AUTH_USERS -eq 1 ] && echo -e "    -> Found entity: ${RED}allAuthenticatedUsers${NC} (Any Authenticated Google Account Access)"
        
        echo "1" > "$ERROR_FLAG_FILE"

        # Chế độ tương tác vá lỗi an toàn (Interactive Fix Tool)
        echo -e "  ${YELLOW}➔ Do you want to REMOVE public access from this bucket? [y/N]:${NC} "
        read -r RESPONSE < /dev/tty
        
        if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
            echo -e "  ${YELLOW}[REMEDIATING] Stripping anonymous bindings from IAM policy...${NC}"

            # Thực thi gỡ bỏ quyền public bằng công cụ gcloud storage tương đương lệnh gsutil iam ch -d
            if [ $HAS_ALL_USERS -eq 1 ]; then
                gcloud storage buckets remove-iam-policy-binding "$BUCKET_URL" --member="allUsers" --all-roles -q &>/dev/null
            fi
            if [ $HAS_AUTH_USERS -eq 1 ]; then
                gcloud storage buckets remove-iam-policy-binding "$BUCKET_URL" --member="allAuthenticatedUsers" --all-roles -q &>/dev/null
            fi

            # Kiểm tra trạng thái lệnh thực thi
            if [ $? -eq 0 ]; then
                echo -e "  ${GREEN}[SUCCESS] Public permissions successfully revoked! Bucket is now private.${NC}"
            else
                echo -e "  ${RED}[FAILED] Revocation failed. Please verify your Storage Admin permissions.${NC}"
            fi
        else
            echo -e "  ${YELLOW}[SKIPPED] Public access kept active. Ensure this bucket holds no sensitive corporate assets.${NC}"
        fi
    else
        echo -e "  ${GREEN}[OK] Secure configuration. Only authorized identities have access.${NC}"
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
    echo -e "${GREEN}[PASSED] Infrastructure Secure. All Cloud Storage buckets are closed to unauthenticated access.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Exposure Risk Present. One or more storage buckets remain open to the public.${NC}"
    exit 1
fi