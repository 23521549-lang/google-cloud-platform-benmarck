#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure 'Access Transparency' is 'Enabled' (Manual)
# Rule ID: 3.3.1.5
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Mã màu ANSI chuẩn
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

# Hàm hiển thị hướng dẫn khắc phục khi dính lỗi hoặc thiếu cấu hình
show_remediation() {
    echo -e "\n--------------------------------------------------------------------------------"
    echo -e "${YELLOW}➔ HƯỚNG DẪN KHẮC PHỤC (REMEDIATION):${NC}"
    echo -e "1. Đảm bảo Tổ chức đã mua gói dịch vụ Support: Premium, Enterprise, Platinum, hoặc Gold."
    echo -e "2. Gán quyền 'Access Transparency Admin' cho tài khoản Admin."
    echo -e "3. Truy cập Cloud Console: ${YELLOW}IAM & Admin > Settings${NC}"
    echo -e "4. Click chọn nút: ${YELLOW}'Enable Access Transparency for Organization'${NC}"
    echo -e "--------------------------------------------------------------------------------"
}

echo -e "${YELLOW}=== CIS AUDIT: KIỂM TRA RULE 3.3.1.5 (ACCESS TRANSPARENCY) ===${NC}"
echo -e "Project ID: ${YELLOW}$PROJECT_ID${NC}\n"

# ==============================================================================
# BƯỚC 1: LẤY ORGANIZATION ID (Sử dụng lệnh gốc an toàn tuyệt đối)
# ==============================================================================
echo "Step 1: Fetching Organization ID from project..."

# Lấy thông tin parent trực tiếp, gom cả luồng lỗi nếu sai project hoặc hết hạn token
PARENT_INFO=$(gcloud projects describe "$PROJECT_ID" --format="value(parent.type, parent.id)" 2>&1)
GCLOUD_PROJECT_STATUS=$?

if [ $GCLOUD_PROJECT_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Không thể kết nối tới Project ID. Vui lòng kiểm tra lại quyền hạn hoặc token login.${NC}"
    echo -e "Chi tiết lỗi từ Google: $PARENT_INFO"
    exit 1
fi

PARENT_TYPE=$(echo "$PARENT_INFO" | awk '{print $1}')
ORG_ID=$(echo "$PARENT_INFO" | awk '{print $2}')

if [ -z "$ORG_ID" ] || [ "$PARENT_TYPE" != "organization" ]; then
    echo -e "${YELLOW}[INFO/PASSED] Project này không nằm trong một Organization (Tài khoản cá nhân hoặc Standalone).${NC}"
    echo -e "${GREEN}➔ Kết quả: Mặc định PASSED (Vì Access Transparency chỉ áp dụng cho cấp Organization).${NC}"
    exit 0
fi

echo -e "➔ Tìm thấy Organization ID: ${YELLOW}$ORG_ID${NC}\n"

# ==============================================================================
# BƯỚC 2: KIỂM TRA TRẠNG THÁI (Bọc lỗi thiếu quyền hạn cấp Tổ chức)
# ==============================================================================
echo "Step 2: Determining if Access Transparency is Enabled..."

# Lấy cấu hình tổ chức
ORG_SETTINGS=$(gcloud beta organizations describe "$ORG_ID" --format="json" 2>&1)
GCLOUD_ORG_STATUS=$?

# Bẫy lỗi nếu tài khoản bị thiếu quyền Organization Viewer / Admin ở cấp Org
if [ $GCLOUD_ORG_STATUS -ne 0 ]; then
    echo -e "${RED}[WARNING] Không thể đọc cấu hình của Organization $ORG_ID do thiếu quyền hạn.${NC}"
    echo -e "${YELLOW}➔ Lý do: Tài khoản cần quyền 'Organization Viewer' ở cấp Root Org để check tự động.${NC}"
    echo -e "${YELLOW}➔ Đánh giá: Cần REVIEW THỦ CÔNG (Manual Verify) trực tiếp trên Cloud Console.${NC}"
    show_remediation
    exit 1
fi

# Phân tích chuỗi JSON thu được
if echo "$ORG_SETTINGS" | grep -q '"accessTransparencySetting"'; then
    IS_ENABLED=$(echo "$ORG_SETTINGS" | grep -A 5 '"accessTransparencySetting"' | grep -i "ENABLED")
    
    if [[ -n "$IS_ENABLED" ]]; then
        echo -e "${GREEN}[PASSED] Access Transparency đã được BẬT (Enabled) cho Organization $ORG_ID.${NC}"
        exit 0
    fi
fi

# Nếu chạy đến đây tức là Org tồn tại nhưng tính năng đang bị TẮT
echo -e "${RED}[FAILED] Access Transparency đang bị TẮT (Not Enabled) trên Organization này.${NC}"
show_remediation
exit 1