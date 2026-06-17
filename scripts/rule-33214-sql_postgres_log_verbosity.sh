#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure ‘Log_error_verbosity’ Database Flag for Cloud SQL 
#                     PostgreSQL Instance Is Set to ‘DEFAULT’ or Stricter (Automated)
# Rule ID: 6.2.1 (Level 2)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 6.2.1 (POSTGRES LOG ERROR VERBOSITY) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching all Cloud SQL PostgreSQL instances..."

# Liệt kê toàn bộ các instance SQL chạy mã nguồn POSTGRES
# Định dạng xuất: name, databaseVersion
SQL_INSTANCES=$(gcloud sql instances list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, databaseVersion)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to query Cloud SQL instances.${NC}"
    echo -e "Details: $SQL_INSTANCES"
    exit 1
fi

# Lọc chỉ lấy các instance Postgres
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

    # Lấy danh sách toàn bộ các cờ đang cấu hình dưới dạng chuỗi JSON thô phục vụ xử lý chuỗi
    # Định dạng lấy ra: name:value;name:value;
    FLAGS_RAW=$(gcloud sql instances describe "$INSTANCE_NAME" --project="$PROJECT_ID" \
        --format="csv[no-heading](settings.databaseFlags.map(name, value))" 2>/dev/null)

    # Tìm xem cờ log_error_verbosity đang mang giá trị gì
    # Cấu trúc chuỗi map của gcloud có dạng: log_error_verbosity:VERBOSE
    VERBOSITY_VALUE=$(echo "$FLAGS_RAW" | tr ';' '\n' | grep "log_error_verbosity:" | cut -d':' -f2)

    # Nếu chưa từng thiết lập cờ này -> Google tự nhận là DEFAULT -> Đạt chuẩn CIS
    if [ -z "$VERBOSITY_VALUE" ]; then
        echo -e "  ${GREEN}[OK] Flag 'log_error_verbosity' is not set explicitly (Defaulting to secure 'DEFAULT').${NC}"
        echo "--------------------------------------------------------------------------------"
        continue
    fi

    echo -e "  -> Current 'log_error_verbosity' setting: ${YELLOW}$VERBOSITY_VALUE${NC}"

    # CIS Rule: Phải là DEFAULT hoặc TERSE. Nếu là VERBOSE -> Vi phạm dữ liệu log
    if [ "$VERBOSITY_VALUE" == "VERBOSE" ] || [ "$VERBOSITY_VALUE" == "verbose" ]; then
        echo -e "  ${RED}[VIOLATION] Value is set to VERBOSE! Risk of leaking system internals via audit logs.${NC}"
        VIOLATION_FOUND=1

        # Chế độ tương tác vá lỗi thông minh (Interactive Remediation Mode)
        echo -e "  ${YELLOW}➔ Do you want to fix this flag by setting it to 'DEFAULT'? [y/N]:${NC} "
        read -r RESPONSE < /dev/tty

        if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
            echo -e "  ${YELLOW}[REMEDIATING] Constructing safe database flags string...${NC}"

            # BÓC TÁCH & GIỮ NGUYÊN CỜ CŨ: Tạo chuỗi flag ghép nối để không bị gcloud ghi đè mất cờ cũ
            # Duyệt qua các cặp key-value cũ, loại bỏ cặp log_error_verbosity cũ đi
            NEW_FLAGS_LIST=()
            if [ -n "$FLAGS_RAW" ]; then
                IFS=';' read -ra ADDR <<< "$FLAGS_RAW"
                for i in "${ADDR[@]}"; do
                    [ -z "$i" ] && continue
                    FLAG_NAME=$(echo "$i" | cut -d':' -f1)
                    FLAG_VAL=$(echo "$i" | cut -d':' -f2)
                    
                    if [ "$FLAG_NAME" != "log_error_verbosity" ]; then
                        NEW_FLAGS_LIST+=("$FLAG_NAME=$FLAG_VAL")
                    fi
                done
            fi
            
            # Thêm cờ log_error_verbosity chuẩn CIS vào danh sách
            NEW_FLAGS_LIST+=("log_error_verbosity=DEFAULT")

            # Chuyển mảng thành dạng chuỗi cách nhau bằng dấu phẩy: flag1=val1,flag2=val2
            FINAL_FLAGS_STRING=$(IFS=,; echo "${NEW_FLAGS_LIST[*]}")

            echo -e "  ${YELLOW}Applying non-destructive patch with flags: $FINAL_FLAGS_STRING...${NC}"
            
            # Thực thi patch lên Cloud SQL Instance
            gcloud sql instances patch "$INSTANCE_NAME" \
                --project="$PROJECT_ID" \
                --database-flags="$FINAL_FLAGS_STRING" \
                -q

            if [ $? -eq 0 ]; then
                echo -e "  ${GREEN}[SUCCESS] Flag 'log_error_verbosity' successfully updated to DEFAULT!${NC}"
            else
                echo -e "  ${RED}[FAILED] Patch execution failed. Check your cloud network or Cloud SQL Admin permissions.${NC}"
            fi
        else
            echo -e "  ${YELLOW}[SKIPPED] Remediation skipped. Instance remains in non-compliant state.${NC}"
        fi
    else
        echo -e "  ${GREEN}[OK] Flag is set to a secure state ($VERBOSITY_VALUE).${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ $VIOLATION_FOUND -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure Secure. All PostgreSQL instances have safe error log verbosity config.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Security Risk Present. Some PostgreSQL databases are logging raw internal code structures.${NC}"
    exit 1
fi