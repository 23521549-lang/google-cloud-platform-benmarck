#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That the ‘Log_disconnections’ Database Flag for 
#                     Cloud SQL PostgreSQL Instance Is Set to ‘On’ (Automated)
# Rule ID: 6.2.3 (Level 1)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 6.2.3 (POSTGRES LOG DISCONNECTIONS) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching all Cloud SQL PostgreSQL instances..."

# Liệt kê toàn bộ các instance SQL chạy mã nguồn POSTGRES
SQL_INSTANCES=$(gcloud sql instances list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, databaseVersion)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to query Cloud SQL instances.${NC}"
    echo -e "Details: $SQL_INSTANCES"
    exit 1
fi

# Lọc riêng các instance chạy PostgreSQL
POSTGRES_INSTANCES=$(echo "$SQL_INSTANCES" | grep -E "POSTGRES_")

if [ -z "$POSTGRES_INSTANCES" ]; then
    echo -e "${GREEN}[PASSED] No PostgreSQL instances found in this project. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Auditing database flags for each PostgreSQL instance...\n"

VIOLATION_FOUND=0

# Duyệt qua từng instance Postgres tìm được
echo "$POSTGRES_INSTANCES" | while IFS=, read -r INSTANCE_NAME DB_VERSION; do
    [ -z "$INSTANCE_NAME" ] && continue

    echo -e "• Checking SQL Instance: ${YELLOW}$INSTANCE_NAME${NC} ($DB_VERSION)"

    # Lấy danh sách toàn bộ các cờ đang cấu hình dưới dạng chuỗi phẳng (Flat format) của gcloud
    FLAGS_RAW=$(gcloud sql instances describe "$INSTANCE_NAME" --project="$PROJECT_ID" \
        --format="csv[no-heading](settings.databaseFlags.map(name, value))" 2>/dev/null)

    # Tìm xem cờ log_disconnections đang mang giá trị gì
    DISCONNECT_VALUE=$(echo "$FLAGS_RAW" | tr ';' '\n' | grep "log_disconnections:" | cut -d':' -f2)

    # Nếu chưa từng thiết lập cờ này -> Google tự nhận là 'off' -> Vi phạm luật CIS
    if [ -z "$DISCONNECT_VALUE" ]; then
        echo -e "  ${RED}[VIOLATION] Flag 'log_disconnections' is NOT set explicitly (Defaulting to unsafe 'off').${NC}"
        DISCONNECT_VALUE="off"
    fi

    echo -e "  -> Current 'log_disconnections' setting: ${YELLOW}$DISCONNECT_VALUE${NC}"

    # CIS Rule: Trạng thái bắt buộc phải là 'on'
    if [ "$DISCONNECT_VALUE" != "on" ] && [ "$DISCONNECT_VALUE" != "ON" ]; then
        [ -z "$VIOLATION_FOUND" ] || [ $VIOLATION_FOUND -eq 0 ] && VIOLATION_FOUND=1

        # Chế độ tương tác sửa lỗi an toàn (Interactive Remediation Mode)
        echo -e "  ${YELLOW}➔ Do you want to enable session disconnection logging by setting it to 'on'? [y/N]:${NC} "
        read -r RESPONSE < /dev/tty

        if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
            echo -e "  ${YELLOW}[REMEDIATING] Extracting and reconstructing database flags...${NC}"

            # THUẬT TOÁN BẢO TOÀN CỜ CŨ: Đọc mảng cờ cũ, loại bỏ cờ log_disconnections cũ nếu có để tránh trùng lặp
            NEW_FLAGS_LIST=()
            if [ -n "$FLAGS_RAW" ]; then
                IFS=';' read -ra ADDR <<< "$FLAGS_RAW"
                for i in "${ADDR[@]}"; do
                    [ -z "$i" ] && continue
                    FLAG_NAME=$(echo "$i" | cut -d':' -f1)
                    FLAG_VAL=$(echo "$i" | cut -d':' -f2)
                    
                    if [ "$FLAG_NAME" != "log_disconnections" ]; then
                        NEW_FLAGS_LIST+=("$FLAG_NAME=$FLAG_VAL")
                    fi
                done
            fi
            
            # Thêm cờ chuẩn CIS vào chuỗi cấu hình mới
            NEW_FLAGS_LIST+=("log_disconnections=on")

            # Ghép mảng thành chuỗi phân tách bởi dấu phẩy: flag1=val1,flag2=val2
            FINAL_FLAGS_STRING=$(IFS=,; echo "${NEW_FLAGS_LIST[*]}")

            echo -e "  ${YELLOW}Applying safe patch configuration: $FINAL_FLAGS_STRING...${NC}"
            
            # Thực thi patch dữ liệu lên Google Cloud API
            gcloud sql instances patch "$INSTANCE_NAME" \
                --project="$PROJECT_ID" \
                --database-flags="$FINAL_FLAGS_STRING" \
                -q

            if [ $? -eq 0 ]; then
                echo -e "  ${GREEN}[SUCCESS] Flag 'log_disconnections' has been successfully enabled!${NC}"
            else
                echo -e "  ${RED}[FAILED] Patch execution failed. Check your IAM permissions (Cloud SQL Admin required).${NC}"
            fi
        else
            echo -e "  ${YELLOW}[SKIPPED] Remediation bypassed. Instance remains non-compliant.${NC}"
        fi
    else
        echo -e "  ${GREEN}[OK] Secure Configuration. Connection tracking is active.${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ $VIOLATION_FOUND -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure Secure. All PostgreSQL instances are tracking session terminations.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Security Deficit. One or more PostgreSQL instances are failing to audit log disconnections.${NC}"
    exit 1
fi