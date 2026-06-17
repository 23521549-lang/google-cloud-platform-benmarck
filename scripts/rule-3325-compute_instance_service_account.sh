#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Instances Are Not Configured To Use the Default Service Account (Automated)
# Rule ID: 4.1
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Điền Custom Service Account an toàn bạn muốn thay thế vào đây nếu chọn chế độ AUTO-FIX
# Nếu để trống, script sẽ chỉ cảnh báo hoặc yêu cầu bạn nhập lúc fix.
TARGET_SECURE_SA=""

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 4.1 (COMPUTE ENGINE DEFAULT SERVICE ACCOUNT) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

# Bước 1: Lấy mã số Project Number để định dạng tên Default Service Account chuẩn
echo "Step 1: Retrieving project number..."
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)" 2>/dev/null)

if [ -z "$PROJECT_NUMBER" ]; then
    echo -e "${RED}[ERROR] Cannot fetch project number. Please check your credentials/permissions.${NC}"
    exit 1
fi

DEFAULT_SA_PATTERN="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
echo -e "➔ Default Service Account Target Pattern: ${YELLOW}$DEFAULT_SA_PATTERN${NC}\n"

# Bước 2: Liệt kê dữ liệu máy ảo dạng CSV
echo "Step 2: Scanning all Compute Engine VM Instances..."
VM_DATA=$(gcloud compute instances list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, zone, status, serviceAccounts[0].email, metadata.labels.goog-gke-node)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to query VM instances from Google Cloud.${NC}"
    echo -e "Details: $VM_DATA"
    exit 1
fi

if [ -z "$VM_DATA" ]; then
    echo -e "${GREEN}[PASSED] No Compute Engine instances found in this project. Compliant by default.${NC}"
    exit 0
fi

VIOLATION_FOUND=0

# Sử dụng vòng lặp xử lý dữ liệu an toàn
echo "$VM_DATA" | while IFS=, read -r VM_NAME VM_ZONE VM_STATUS VM_SA IS_GKE_NODE; do
    [ -z "$VM_NAME" ] && continue

    echo -e "• VM Instance: ${YELLOW}$VM_NAME${NC} | Zone: $VM_ZONE | Status: $VM_STATUS"

    # Miễn trừ ngoại lệ (Exception Logic): Bỏ qua các Node được tạo bởi GKE (Google Kubernetes Engine)
    if [[ "$VM_NAME" =~ ^gke- ]] || [ "$IS_GKE_NODE" == "true" ] || [ "$IS_GKE_NODE" == "True" ]; then
        echo -e "  ${GREEN}[EXEMPTED] GKE Node cluster instance detected. Excluded from CIS rule 4.1.${NC}"
        continue
    fi

    # Kiểm tra xem VM có đang xài Default Service Account nguy hiểm hay không
    if [ "$VM_SA" == "$DEFAULT_SA_PATTERN" ]; then
        echo -e "  ${RED}[VIOLATION] VM is utilizing the high-privilege Default Service Account (roles/editor).${NC}"
        VIOLATION_FOUND=1

        # Chế độ tương tác vá lỗi an toàn (Interactive Fix Tool)
        echo -e "  ${YELLOW}➔ Do you want to remediate this VM now? (Requires Stopping/Starting VM) [y/N]:${NC} "
        read -r RESPONSE < /dev/tty # Đọc trực tiếp từ terminal tty để tránh gãy luồng loop
        
        if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
            # Kiểm tra tài khoản thay thế
            if [ -z "$TARGET_SECURE_SA" ]; then
                echo -e "  ${YELLOW}Please enter the email of the NEW Custom Service Account to attach:${NC} "
                read -r TARGET_SECURE_SA < /dev/tty
            fi

            if [ -z "$TARGET_SECURE_SA" ]; then
                echo -e "  ${RED}[SKIPPED] No target service account provided. Remediation canceled for $VM_NAME.${NC}"
                continue
            fi

            echo -e "  ${YELLOW}[1/3] Stopping VM instance (Mandatory for SA changes)...${NC}"
            gcloud compute instances stop "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q

            echo -e "  ${YELLOW}[2/3] Setting new Secure Custom Service Account...${NC}"
            gcloud compute instances set-service-account "$VM_NAME" \
                --zone="$VM_ZONE" \
                --project="$PROJECT_ID" \
                --service-account="$TARGET_SECURE_SA" \
                --scopes=cloud-platform -q

            if [ $? -eq 0 ]; then
                echo -e "  ${GREEN}[SUCCESS] Service account updated successfully.${NC}"
                echo -e "  ${YELLOW}[3/3] Restarting VM instance back to original status...${NC}"
                gcloud compute instances start "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q
                echo -e "  ${GREEN}[REMEDIATION COMPLETE] VM $VM_NAME is now compliant!${NC}"
            else
                echo -e "  ${RED}[ERROR] Failed to update Service Account. Attempting to restart VM anyway...${NC}"
                gcloud compute instances start "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q
            fi
        else
            echo -e "  ${YELLOW}[SKIPPED] Manual review required. Remediation skipped to avoid downtime.${NC}"
        fi
    else
        echo -e "  ${GREEN}[OK] Secure Configuration. Custom Service Account in use: ($VM_SA)${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ $VIOLATION_FOUND -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Excellent! No production instances are utilizing the default Editor service account.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] One or more standalone instances are currently exposed with default wide-open privileges.${NC}"
    exit 1
fi