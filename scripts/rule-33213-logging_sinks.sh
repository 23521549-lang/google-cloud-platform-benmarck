#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Sinks Are Configured for All Log Entries (Automated)
# Rule ID: 2.2
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 2.2 (ALL LOGS INCLUSION SINK BASELINE) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Listing and analyzing all Logging Sinks in the project..."

# Lấy danh sách Sinks kèm theo bộ lọc filter của nó bằng định dạng CSV của gcloud
SINKS_DATA=$(gcloud logging sinks list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, destination, filter)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to query logging sinks from Google Cloud.${NC}"
    echo -e "Details: $SINKS_DATA"
    exit 1
fi

COMPLIANT_SINK_FOUND=0

if [ -n "$SINKS_DATA" ]; then
    # Duyệt qua từng Sink để bóc tách cấu hình filter
    echo "$SINKS_DATA" | while IFS=, read -r SINK_NAME SINK_DEST SINK_FILTER; do
        [ -z "$SINK_NAME" ] && continue

        # Chuẩn hóa chuỗi filter
        CLEAN_FILTER=$(echo "$SINK_FILTER" | xargs)

        echo -e "• Found Sink: ${YELLOW}$SINK_NAME${NC} | Destination: $SINK_DEST"

        # BỔ SUNG LOGIC: GCP trả về chữ "(empty filter)" hoặc rỗng, hoặc "true", "*" nghĩa là không có bộ lọc (Bắt hết log)
        if [ -z "$CLEAN_FILTER" ] || [ "$CLEAN_FILTER" == "(empty filter)" ] || [ "$CLEAN_FILTER" == "true" ] || [ "$CLEAN_FILTER" == "*" ]; then
            echo -e "  ${GREEN}[OK] This sink has an empty/all-inclusive filter. Capturing 100% of logs.${NC}"
            echo "1" > /tmp/sink_compliant_flag.txt # Ghi trạng thái hợp lệ ra file tạm để tránh lỗi subshell
        else
            echo -e "  [INFO] Inclusion filter is restricted: '$CLEAN_FILTER' (Does not capture all logs)."
        fi
        echo "--------------------------------------------------------------------------------"
    done
fi

# Kiểm tra trạng thái hợp lệ từ file tạm
if [ -f /tmp/sink_compliant_flag.txt ]; then
    COMPLIANT_SINK_FOUND=1
    rm -f /tmp/sink_compliant_flag.txt
fi

# ==============================================================================
# REMEDIATION / VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="

if [ $COMPLIANT_SINK_FOUND -eq 1 ]; then
    echo -e "${GREEN}[PASSED] Excellent! A centralized log routing sink exists for all log entries.${NC}"
    exit 0
else
    echo -e "${RED}[VIOLATION] No logging sink found with an empty inclusion filter. Critical logs are not archived.${NC}"
    
    # Chế độ tương tác sửa lỗi thông minh (Interactive Remediation Mode)
    echo -e "${YELLOW}➔ Do you want to auto-create a standard CIS Compliant Log Sink now? [y/N]:${NC} "
    read -r RESPONSE < /dev/tty
    
    if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
        echo -e "${YELLOW}Enter the target Storage Bucket Name to store the archived logs:${NC} "
        read -r DEST_BUCKET < /dev/tty
        
        if [ -z "$DEST_BUCKET" ]; then
            echo -e "${RED}[ERROR] Bucket name cannot be empty. Remediation aborted.${NC}"
            exit 1
        fi

        SINK_NAME="cis-all-logs-central-sink"
        FULL_DEST_PATH="storage.googleapis.com/${DEST_BUCKET}"

        echo -e "${YELLOW}[REMEDIATING] Creating global log sink '$SINK_NAME'...${NC}"
        
        gcloud logging sinks create "$SINK_NAME" "$FULL_DEST_PATH" \
            --project="$PROJECT_ID" \
            -q

        if [ $? -eq 0 ]; then
            echo -e "${GREEN}[SUCCESS] Log Sink '$SINK_NAME' created successfully!${NC}"
            echo -e "${GREEN}[PASSED] Infrastructure is now compliant with CIS Rule 2.2.${NC}"
            exit 0
        else
            echo -e "${RED}[FAILED] API rejected sink creation. Please fix your IAM permissions first.${NC}"
            exit 1
        fi
    else
        echo -e "${YELLOW}[SKIPPED] Remediation deferred. Your infrastructure remains non-compliant.${NC}"
        exit 1
    fi
fi