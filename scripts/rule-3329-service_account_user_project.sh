#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That IAM Users Are Not Assigned the Service 
#                     Account User or Service Account Token Creator Roles at Project Level (Automated)
# Rule ID: 1.6
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 1.6 (PROJECT-LEVEL SA ACCESS CONTROL) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching Project-level IAM Policy bindings..."

# Lấy dữ liệu IAM Policy dưới dạng CSV phẳng (Flat format) cách nhau bằng dấu phẩy
IAM_DATA=$(gcloud projects get-iam-policy "$PROJECT_ID" \
    --format="csv[no-heading](bindings.role, bindings.members[])" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve IAM Policy for project $PROJECT_ID.${NC}"
    echo -e "Details: $IAM_DATA"
    exit 1
fi

if [ -z "$IAM_DATA" ]; then
    echo -e "${GREEN}[PASSED] No IAM bindings found. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Auditing users against Project-Level Service Account Roles...\n"

# Sử dụng file tạm để đồng bộ trạng thái lỗi xuyên suốt vòng lặp Bash pipe
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Mục tiêu tìm kiếm các role vi phạm
TARGET_ROLE_1="roles/iam.serviceAccountUser"
TARGET_ROLE_2="roles/iam.serviceAccountTokenCreator"

# Duyệt qua từng dòng mapping giữa Role và Member trong IAM
echo "$IAM_DATA" | while IFS=, read -r ROLE MEMBER; do
    [ -z "$ROLE" ] || [ -z "$MEMBER" ] && continue

    # Kiểm tra xem binding hiện tại có chứa một trong hai role nguy hiểm tại Project level không
    if [ "$ROLE" == "$TARGET_ROLE_1" ] || [ "$ROLE" == "$TARGET_ROLE_2" ]; then
        
        # Chỉ áp dụng cho định danh người dùng thực tế hoặc nhóm (user:, group:, domain:), bỏ qua robot hệ thống nếu có
        if [[ "$MEMBER" =~ ^(user|group|domain): ]]; then
            
            echo -e "• Identity : ${YELLOW}$MEMBER${NC}"
            echo -e "  ${RED}[VIOLATION] Assigned Dangerous Role at Project Level: $ROLE${NC}"
            echo "1" > "$ERROR_FLAG_FILE"

            # Chế độ tương tác sửa lỗi an toàn (Interactive Remediation Mode)
            echo -e "  ${YELLOW}➔ Do you want to REVOKE this project-level role from this identity? [y/N]:${NC} "
            read -r RESPONSE < /dev/tty
            
            if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
                echo -e "  ${YELLOW}[REMEDIATING] Revoking binding from Project level...${NC}"
                
                # Thực thi lệnh loại bỏ policy binding của gcloud
                gcloud projects remove-iam-policy-binding "$PROJECT_ID" \
                    --member="$MEMBER" \
                    --role="$ROLE" \
                    -q

                if [ $? -eq 0 ]; then
                    echo -e "  ${GREEN}[SUCCESS] Successfully removed '$ROLE' from $MEMBER!${NC}"
                else
                    echo -e "  ${RED}[FAILED] Action denied. Check your IAM permissions (IAM Security Admin/Owner required).${NC}"
                fi
            else
                echo -e "  ${YELLOW}[SKIPPED] Left intact. Please consider re-assigning this role at the specific Resource Level.${NC}"
            fi
            echo "--------------------------------------------------------------------------------"
        fi
    fi
done

# Đọc kết quả tổng kết cuối cùng từ file tạm
FINAL_ERROR_STATUS=$(cat "$ERROR_FLAG_FILE")
rm -f "$ERROR_FLAG_FILE"

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ "$FINAL_ERROR_STATUS" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure Secure. No users hold Service Account control privileges at Project Level.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Security Risk Present. Project-level bindings for Service Account execution still exist.${NC}"
    exit 1
fi