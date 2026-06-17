#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Service Account Has No Admin Privileges (Automated)
# Rule ID: 1.5 / 3.3.2.8
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 1.5 (SERVICE ACCOUNT PRIVILEGE CONTROL) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching IAM Policy bindings from the project..."

# Lấy dữ liệu IAM Policy dưới dạng bảng phẳng (Flat format) cách nhau bằng dấu phẩy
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

echo -e "Step 2: Auditing User-Managed Service Accounts against Admin/Editor/Owner roles...\n"

# Sử dụng file tạm để xử lý vấn đề biến bị reset trong subshell của vòng lặp Bash pipe
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Duyệt qua từng dòng mapping giữa Role và Member trong IAM
echo "$IAM_DATA" | while IFS=, read -r ROLE MEMBER; do
    [ -z "$ROLE" ] || [ -z "$MEMBER" ] && continue

    # Lọc ĐÚNG đối tượng: Chỉ quét các thành viên là serviceAccount
    if [[ "$MEMBER" =~ ^serviceAccount: ]]; then
        SA_EMAIL=$(echo "$MEMBER" | sed 's/serviceAccount://')

        # CIS RULE: Chỉ áp dụng cho tài khoản do Người dùng TỰ TẠO (User-created)
        # Định dạng chuẩn: [TÊN_SA]@[PROJECT_ID].iam.gserviceaccount.com
        if [[ "$SA_EMAIL" =~ @"${PROJECT_ID}".iam.gserviceaccount.com$ ]]; then
            
            IS_VIOLATION=0
            # Kiểm tra xem role có chứa từ 'admin', 'Admin', 'editor', hoặc 'owner' hay không
            if [[ "$ROLE" =~ [Aa]dmin ]] || [ "$ROLE" == "roles/editor" ] || [ "$ROLE" == "roles/owner" ]; then
                IS_VIOLATION=1
            fi

            if [ $IS_VIOLATION -eq 1 ]; then
                echo -e "• Service Account: ${YELLOW}$SA_EMAIL${NC}"
                echo -e "  ${RED}[VIOLATION] Holding Over-Privileged Role: $ROLE${NC}"
                echo "1" > "$ERROR_FLAG_FILE"

                # Chế độ tương tác sửa lỗi an toàn (Interactive Fix Tool)
                echo -e "  ${YELLOW}➔ Do you want to REVOKE this admin role from the Service Account? [y/N]:${NC} "
                read -r RESPONSE < /dev/tty
                
                if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
                    echo -e "  ${YELLOW}[REMEDIATING] Removing policy binding...${NC}"
                    
                    gcloud projects remove-iam-policy-binding "$PROJECT_ID" \
                        --member="serviceAccount:$SA_EMAIL" \
                        --role="$ROLE" \
                        -q

                    if [ $? -eq 0 ]; then
                        echo -e "  ${GREEN}[SUCCESS] Successfully revoked '$ROLE' from $SA_EMAIL!${NC}"
                        # Nếu hạ quyền thành công dòng này tạm thời không tính là lỗi nữa khi quét lại ở phiên tiếp theo
                    else
                        echo -e "  ${RED}[FAILED] Action denied. Ensure you have 'IAM Security Admin' or 'Owner' permissions.${NC}"
                    fi
                else
                    echo -e "  ${YELLOW}[SKIPPED] Kept active. Please manually assign safer minimal roles (Least Privilege).${NC}"
                fi
                echo "--------------------------------------------------------------------------------"
            fi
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
    echo -e "${GREEN}[PASSED] Infrastructure Secure. No user-created service accounts possess excessive Admin/Editor privileges.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Security Risk Present. One or more user-managed service accounts are still holding elevated administrative access.${NC}"
    exit 1
fi