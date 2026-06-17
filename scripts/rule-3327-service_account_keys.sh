#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That There Are Only GCP-Managed Service Account Keys 
#                     for Each Service Account (Automated)
# Rule ID: 4.4
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 4.4 (SERVICE ACCOUNT KEY TYPE CONTROL) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching all Service Accounts in the project..."

# Liệt kê toàn bộ danh sách Email Service Account trong dự án
SA_LIST=$(gcloud iam service-accounts list --project="$PROJECT_ID" --format="value(email)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve service accounts listing from the project.${NC}"
    echo -e "Details: $SA_LIST"
    exit 1
fi

if [ -z "$SA_LIST" ]; then
    echo -e "${GREEN}[PASSED] No Service Accounts found in this project. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Checking for insecure User-Managed Keys for each account...\n"

VIOLATION_FOUND=0

# Duyệt qua từng Service Account để quét sâu cấu trúc mã khóa (Keys)
echo "$SA_LIST" | while read -r SA_EMAIL; do
    [ -z "$SA_EMAIL" ] && continue

    echo -e "• Checking Account: ${YELLOW}$SA_EMAIL${NC}"

    # Lấy danh sách key thuộc tài khoản dịch vụ này bằng định dạng CSV của gcloud
    KEYS_DATA=$(gcloud iam service-accounts keys list --iam-account="$SA_EMAIL" --project="$PROJECT_ID" \
        --format="csv[no-heading](name.basename(), keyType)" 2>/dev/null)

    # Nếu không tìm thấy key nào hoặc lỗi quyền truy cập tài khoản đó
    if [ -z "$KEYS_DATA" ]; then
        echo -e "  [INFO] No cryptographic keys found for this service account."
        echo "--------------------------------------------------------------------------------"
        continue
    fi

    HAS_USER_KEY=0

    # Phân tích từng mã khóa
    echo "$KEYS_DATA" | while IFS=, read -r KEY_ID KEY_TYPE; do
        [ -z "$KEY_ID" ] && continue

        # Nếu phát hiện loại khóa là USER_MANAGED (do người dùng tự tạo ra)
        if [ "$KEY_TYPE" == "USER_MANAGED" ]; then
            echo -e "  ${RED}[VIOLATION] Found Insecure Key! ID: $KEY_ID | Type: $KEY_TYPE${NC}"
            HAS_USER_KEY=1
            VIOLATION_FOUND=1

            # Chế độ tương tác vá lỗi xóa key an toàn (Interactive Deletion Mode)
            echo -e "  ${YELLOW}➔ Do you want to PERMANENTLY DELETE this user-managed key from GCP? [y/N]:${NC} "
            read -r RESPONSE < /dev/tty
            
            if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
                echo -e "  ${RED}[DELETING] Revoking and destroying key $KEY_ID...${NC}"
                
                # Thực thi lệnh xóa key gốc của gcloud iam
                gcloud iam service-accounts keys delete "$KEY_ID" \
                    --iam-account="$SA_EMAIL" \
                    --project="$PROJECT_ID" \
                    -q

                if [ $? -eq 0 ]; then
                    echo -e "  ${GREEN}[SUCCESS] Insecure user key has been successfully expunged!${NC}"
                else
                    echo -e "  ${RED}[FAILED] Eradication failed. Check your IAM permissions (Owner/IAM Admin required).${NC}"
                fi
            else
                echo -e "  ${YELLOW}[SKIPPED] Key kept active. Ensure it is stored securely and rotated regularly.${NC}"
            fi
        else
            # Khóa dạng SYSTEM_MANAGED do Google tự động sinh và tự xoay vòng -> Hợp lệ
            echo -e "  ${GREEN}[OK] Secure Google-managed key discovered (ID: $KEY_ID).${NC}"
        fi
    done
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ $VIOLATION_FOUND -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Verification complete. Strict compliance met: 100% GCP-Managed keys in use.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Audit finished. Unmanaged user keys are still present within the project environment.${NC}"
    exit 1
fi