#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure that Multi-Factor Authentication is 'Enabled' for All Non-Service Accounts (Manual)
# Rule ID: 3.3.1.3 (Tương đương 1.2 trong CIS)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI chuẩn cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUDIT: KIỂM TRA RULE 3.3.1.3 (MFA FOR NON-SERVICE ACCOUNTS) ===${NC}"
echo -e "Project ID: ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Identifying non-service accounts (Quét danh sách tài khoản người dùng)..."

# Lấy chính xác danh sách các tài khoản 'user:' gán trực tiếp trong IAM Policy
USERS=$(gcloud projects get-iam-policy "$PROJECT_ID" \
    --flatten="bindings[].members" \
    --filter="bindings.members:user:*" \
    --format="value(bindings.members)" 2>/dev/null | sort -u)

if [ -z "$USERS" ]; then
    echo -e "${GREEN}[PASSED] Không tìm thấy tài khoản người dùng (user:*) nào được gán quyền trực tiếp trong IAM.${NC}"
    echo -e "${GREEN}Project này hiện tại chỉ sử dụng Service Accounts hoặc Groups (Tuân thủ mặc định).${NC}"
    exit 0
fi

NON_COMPLIANT_COUNT=0
NEED_MANUAL_REVIEW=0

echo -e "\nStep 2: Verifying Multi-Factor Authentication status (Kiểm tra trạng thái MFA)..."
echo "--------------------------------------------------------------------------------"

for item in $USERS; do
    # Loại bỏ tiền tố 'user:' để lấy email sạch
    EMAIL=${item#user:}
    
    echo -n "• Tài khoản: $EMAIL -> "
    
    # Cách kiểm tra tự động tốt nhất: Quét Cloud Audit Logs xem user này có log đăng nhập bằng MFA không
    MFA_LOG_CHECK=$(gcloud logging read "protoPayload.authenticationInfo.principalEmail=\"$EMAIL\" AND protoPayload.authenticationInfo.multiFactorAuthInfo:*" \
        --project="$PROJECT_ID" --limit=1 2>/dev/null)

    if [[ -n "$MFA_LOG_CHECK" ]]; then
        echo -e "${GREEN}[OK] Đã phát hiện log đăng nhập sử dụng MFA.${NC}"
    else
        # Xử lý theo khuyến nghị của CIS (Manual Verify)
        if [[ "$EMAIL" == *"@gmail.com" ]]; then
            echo -e "${YELLOW}[MANUAL REVIEW] Tài khoản Gmail cá nhân. Phải check thủ công trong Google Account.${NC}"
            ((NEED_MANUAL_REVIEW++))
        else
            echo -e "${RED}[WARNING / VIOLATION] Chưa có log xác thực MFA trong Project này!${NC}"
            ((NON_COMPLIANT_COUNT++))
        fi
    fi
done

echo "--------------------------------------------------------------------------------"
echo -e "\n=== KẾT LUẬN KIỂM TRA (CIS BENCHMARK STATUS) ==="

if [ "$NON_COMPLIANT_COUNT" -eq 0 ] && [ "$NEED_MANUAL_REVIEW" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Toàn bộ Non-Service Accounts đã được bật và xác thực qua MFA.${NC}"
    exit 0
elif [ "$NON_COMPLIANT_COUNT" -gt 0 ]; then
    echo -e "${RED}[FAILED] Phát hiện $NON_COMPLIANT_COUNT tài khoản nghi vấn chưa bật MFA. Cần cấu hình lại.${NC}"
    exit 1
else
    echo -e "${YELLOW}[WARNING] Cần kiểm tra thủ công (Manual Verify) thêm $NEED_MANUAL_REVIEW tài khoản bên ngoài tổ chức.${NC}"
    exit 0
fi