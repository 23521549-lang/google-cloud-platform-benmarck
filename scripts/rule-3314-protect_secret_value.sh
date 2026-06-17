#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure Secrets are Not Stored in Cloud Functions Environment Variables (Manual)
# Rule ID: 3.3.1.4 (Tương đương 1.17 trong tài liệu CIS bạn cung cấp)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI chuẩn cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUDIT: KIỂM TRA RULE 3.3.1.4 (CLOUD FUNCTIONS SECRETS) ===${NC}"
echo -e "Project ID: ${YELLOW}$PROJECT_ID${NC}\n"

# ==============================================================================
# AUDIT PHASE 1: Determine if Secret Manager API is 'Enabled' for your Project
# ==============================================================================
echo "--- AUDIT PHASE 1: Checking Secret Manager API Status ---"
echo "Running: gcloud services list..."

SECRET_API_CHECK=$(gcloud services list --project="$PROJECT_ID" \
    --filter="config.name:secretmanager.googleapis.com" \
    --format="value(config.name)" 2>/dev/null)

if [[ "$SECRET_API_CHECK" == "secretmanager.googleapis.com" ]]; then
    echo -e "${GREEN}[OK] Secret Manager API is ENABLED for this project.${NC}\n"
    API_STATUS="PASSED"
else
    echo -e "${RED}[VIOLATION] Secret Manager API is NOT ENABLED!${NC}"
    echo -e "${YELLOW}➔ Remediation: Run 'gcloud services enable secretmanager.googleapis.com' to enable it.${NC}\n"
    API_STATUS="FAILED"
fi


# ==============================================================================
# AUDIT PHASE 2: Determine if Confidential Information is Stored in Functions
# ==============================================================================
echo "--- AUDIT PHASE 2: Reviewing Cloud Functions Environment Variables ---"
echo "Running: gcloud functions list..."

# Lấy danh sách các function kèm theo vùng (region) để chạy lệnh describe chính xác
FUNCTIONS=$(gcloud functions list --project="$PROJECT_ID" --format="value(name,region)" 2>/dev/null)

if [ -z "$FUNCTIONS" ]; then
    echo -e "${GREEN}[PASSED] Không tìm thấy Cloud Functions nào trong project này để quét.${NC}"
    # Nếu API hỏng hoặc dự án sạch thì đánh giá dựa trên Phase 1
    if [ "$API_STATUS" == "PASSED" ]; then exit 0; else exit 1; fi
fi

# Các từ khóa nhạy cảm (secrets) dựa trên Rationale của CIS nhằm rà soát Cleartext
SECRET_KEYWORDS="password|secret|key|token|credential|api_key|private|auth|cert|connectionstring"
VIOLATION_COUNT=0

echo "Reviewing settings for buildEnvironmentVariables and environmentVariables..."
echo "--------------------------------------------------------------------------------"

# Đọc từng dòng kết quả từ danh sách functions
echo "$FUNCTIONS" | while read -r NAME REGION; do
    echo -e "• Checking Function: ${YELLOW}$NAME${NC} (Region: $REGION)"
    
    # Thực hiện lệnh 'gcloud functions describe' theo tài liệu CIS hướng dẫn
    # Lấy cả environmentVariables và buildEnvironmentVariables (hỗ trợ cả cấu hình Gen 1 & Gen 2)
    FUNC_DETAILS=$(gcloud functions describe "$NAME" --region="$REGION" --project="$PROJECT_ID" \
        --format="json(environmentVariables, buildEnvironmentVariables, serviceConfig.environmentVariables, buildConfig.environmentVariables)" 2>/dev/null)

    # Kiểm tra xem chuỗi JSON trả về có chứa từ khóa nhạy cảm không
    MATCHED_SECRETS=$(echo "$FUNC_DETAILS" | grep -Ei "$SECRET_KEYWORDS")
    
    if [[ -n "$MATCHED_SECRETS" ]]; then
        echo -e "  ${RED}[WARNING/VIOLATION] Phát hiện biến môi trường (hoặc build env) có khả năng chứa bí mật: ${NC}"
        # Xuất các dòng nghi vấn chứa secret (loại bỏ dấu ngoặc nhọn để dễ nhìn)
        echo "$FUNC_DETAILS" | grep -Ei "$SECRET_KEYWORDS" | tr -d '{}[]"'
        echo -e "  ${YELLOW}➔ Remediation: Hãy migrate các biến này vào Secret Manager và cấu hình lại Cloud Function.${NC}"
        ((VIOLATION_COUNT++))
    else
        echo -e "  ${GREEN}[OK] Không phát hiện từ khóa nhạy cảm lưu trong biến môi trường (Cleartext).${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CONCLUSION
# ==============================================================================
echo -e "\n=== KẾT LUẬN KIỂM TRA (CIS BENCHMARK STATUS) ==="

# Quét nhanh lại tổng số lượng dòng dính lỗi bằng bộ lọc JSON trực tiếp để trả ra Exit Code chuẩn
TOTAL_ENV_VIOLATIONS=$(gcloud functions list --project="$PROJECT_ID" --format="json" 2>/dev/null \
    | grep -Ei "$SECRET_KEYWORDS" | wc -l)

if [ "$API_STATUS" == "PASSED" ] && [ "$TOTAL_ENV_VIOLATIONS" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Project hoàn toàn tuân thủ rule 3.3.1.4.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Cần xử lý các lỗi bảo mật được liệt kê phía trên (Secret API chưa bật hoặc Env chứa Secret).${NC}"
    exit 1
fi