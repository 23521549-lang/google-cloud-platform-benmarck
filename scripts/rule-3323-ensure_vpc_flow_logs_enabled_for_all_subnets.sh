#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure that VPC Flow Logs is Enabled for Every Subnet
# Rule ID: 3.3.2.3 (Automated Audit & Immediate Auto-Fix Mode)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 3.3.2.3 (AUDIT & IMMEDIATE FIX) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching subnet configurations from Google Cloud CLI..."

# Lấy dữ liệu dạng CSV từ gcloud
SUBNETS_DATA=$(gcloud compute networks subnets list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, region.basename(), purpose, enableFlowLogs, logConfig.aggregationInterval, logConfig.flowSampling, logConfig.metadata, logConfig.filterExpr)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve subnet listings from the project.${NC}"
    echo -e "Google API Error details: $SUBNETS_DATA"
    exit 1
fi

if [ -z "$SUBNETS_DATA" ]; then
    echo -e "${GREEN}[PASSED] No VPC subnets found in this project. Compliant by default.${NC}"
    exit 0
fi

echo -e "Step 2: Scanning and automatically fixing non-compliant subnets...\n"

# Sử dụng file tạm để đồng bộ trạng thái lỗi xuyên suốt vòng lặp
ERROR_FLAG_FILE=$(mktemp)
echo "0" > "$ERROR_FLAG_FILE"

# Duyệt qua từng subnet
echo "$SUBNETS_DATA" | while IFS=, read -r NAME REGION PURPOSE FLOW_ENABLED INTERVAL SAMPLING METADATA FILTER; do
    [ -z "$NAME" ] && continue

    echo -e "• Subnet: ${YELLOW}$NAME${NC} | Region: $REGION | Purpose: $PURPOSE"

    # Miễn trừ cho proxy subnets (Internal HTTP(S) Load Balancer) theo tài liệu CIS
    if [[ "$PURPOSE" == "INTERNAL_HTTPS_LOAD_BALANCER" || "$PURPOSE" == "REGIONAL_MANAGED_PROXY" ]]; then
        echo -e "  ${GREEN}[EXEMPTED] Proxy-only subnet does not support VPC Flow Logs.${NC}"
        continue
    fi

    SUBNET_VIOLATED=0
    
    # Kiểm tra xem Flow Logs có bị tắt hoặc cấu hình sai thông số, hoặc bị dính bộ lọc (filter) không
    if [ "$FLOW_ENABLED" != "True" ] && [ "$FLOW_ENABLED" != "true" ]; then
        echo -e "  ${RED}[VIOLATION] VPC Flow Logs is DISABLED.${NC}"
        SUBNET_VIOLATED=1
    elif [ "$INTERVAL" != "INTERVAL_5_SEC" ] || [ "$SAMPLING" != "1" ] && [ "$SAMPLING" != "1.0" ] || [ "$METADATA" != "INCLUDE_ALL_METADATA" ] || [ -n "$FILTER" ]; then
        echo -e "  ${RED}[VIOLATION] Misconfigured params (Interval: $INTERVAL | Sampling: $SAMPLING | Metadata: $METADATA | Filter: $FILTER).${NC}"
        SUBNET_VIOLATED=1
    fi

    # Nếu phát hiện bất kỳ lỗi nào, tiến hành vá lỗi tự động ngay tại chỗ
    if [ $SUBNET_VIOLATED -eq 1 ]; then
        echo -e "  ${YELLOW}➔ [AUTO-FIXING] Clearing filters and enforcing CIS baseline parameters...${NC}"
        
        # Thực thi lệnh gcloud chính xác để ghi đè cấu hình chuẩn bảo mật
        # Sử dụng --logging-filter-expr="true" để vô hiệu hóa việc lọc bớt dữ liệu log
        gcloud compute networks subnets update "$NAME" \
            --region="$REGION" \
            --project="$PROJECT_ID" \
            --enable-flow-logs \
            --logging-aggregation-interval=interval-5-sec \
            --logging-flow-sampling=1 \
            --logging-metadata=include-all \
            --logging-filter-expr="true" \
            -q
        
        if [ $? -eq 0 ]; then
            echo -e "  ${GREEN}[SUCCESS] Subnet $NAME has been successfully remediated and is now compliant!${NC}"
        else
            echo -e "  ${RED}[FAILED] Failed to update configuration for subnet $NAME.${NC}"
            echo "1" > "$ERROR_FLAG_FILE" # Đánh dấu lỗi nếu gcloud update thất bại
        fi
    else
        echo -e "  ${GREEN}[OK] Fully Compliant with CIS parameters.${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# Đọc kết quả tổng hợp cuối cùng
FINAL_ERROR_STATUS=$(cat "$ERROR_FLAG_FILE")
rm -f "$ERROR_FLAG_FILE"

# ==============================================================================
# FINAL VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ "$FINAL_ERROR_STATUS" -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure is clean. All subnets are tracking traffic without filtration.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Auto-fix completed but some subnets failed to update due to API or permission restrictions.${NC}"
    exit 1
fi