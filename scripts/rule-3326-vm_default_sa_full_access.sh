#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Instances Are Not Configured To Use the Default 
#                     Service Account With Full Access to All Cloud APIs (Automated)
# Rule ID: 4.2
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Điền Custom Service Account an toàn bạn muốn thay thế vào đây nếu tiến hành vá lỗi
TARGET_SECURE_SA=""

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 4.2 (DEFAULT SA WITH FULL ACCESS SCOPE) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

# Bước 1: Lấy mã số Project Number để tạo định dạng Default SA
echo "Step 1: Retrieving project number..."
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)" 2>/dev/null)

if [ -z "$PROJECT_NUMBER" ]; then
    echo -e "${RED}[ERROR] Cannot fetch project number. Please check credentials or permissions.${NC}"
    exit 1
fi

DEFAULT_SA_PATTERN="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
FULL_ACCESS_SCOPE="https://www.googleapis.com/auth/cloud-platform"

echo -e "➔ Default Service Account Target : ${YELLOW}$DEFAULT_SA_PATTERN${NC}"
echo -e "➔ Dangerous Access Scope Target : ${YELLOW}$FULL_ACCESS_SCOPE${NC}\n"

# Bước 2: Liệt kê dữ liệu máy ảo sử dụng format của gcloud để bóc tách thông tin
echo "Step 2: Scanning all Compute Engine VM Instances..."
VM_DATA=$(gcloud compute instances list --project="$PROJECT_ID" \
    --format="csv[no-heading](name, zone, status, serviceAccounts[0].email, serviceAccounts[0].scopes, metadata.labels.goog-gke-node)" 2>&1)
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

# Duyệt qua từng máy ảo cấu hình trong hệ thống
echo "$VM_DATA" | while IFS=, read -r VM_NAME VM_ZONE VM_STATUS VM_SA VM_SCOPES IS_GKE_NODE; do
    [ -z "$VM_NAME" ] && continue

    echo -e "• VM Instance: ${YELLOW}$VM_NAME${NC} | Zone: $VM_ZONE | Status: $VM_STATUS"

    # Miễn trừ ngoại lệ (Exception Logic): Bỏ qua các node hạ tầng thuộc cụm GKE Cluster
    if [[ "$VM_NAME" =~ ^gke- ]] || [ "$IS_GKE_NODE" == "true" ] || [ "$IS_GKE_NODE" == "True" ]; then
        echo -e "  ${GREEN}[EXEMPTED] GKE Node cluster instance detected. Excluded from CIS rule 4.2.${NC}"
        continue
    fi

    # Kiểm tra điều kiện vi phạm kép: Sử dụng Default SA VÀ dính Full Access Scope (cloud-platform)
    # Lưu ý gcloud trả về danh sách scope cách nhau bằng dấu chấm phẩy (;), dùng grep kiểm tra chuỗi
    if [ "$VM_SA" == "$DEFAULT_SA_PATTERN" ] && echo "$VM_SCOPES" | grep -q "$FULL_ACCESS_SCOPE"; then
        echo -e "  ${RED}[VIOLATION] Critical Risk! VM uses Default SA with dangerous 'Full Access to All Cloud APIs' scope.${NC}"
        VIOLATION_FOUND=1

        # Chế độ tương tác vá lỗi an toàn (Interactive Remediation)
        echo -e "  ${YELLOW}➔ Do you want to fix this VM now? (Will STOP and update the VM) [y/N]:${NC} "
        read -r RESPONSE < /dev/tty
        
        if [[ "$RESPONSE" =~ ^[Yy]$ ]]; then
            # Nếu biến TARGET_SECURE_SA trên đầu trống, yêu cầu nhập thủ công
            if [ -z "$TARGET_SECURE_SA" ]; then
                echo -e "  ${YELLOW}Please enter the email of the NEW Custom Service Account to attach:${NC} "
                read -r TARGET_SECURE_SA < /dev/tty
            fi

            if [ -z "$TARGET_SECURE_SA" ]; then
                echo -e "  ${RED}[SKIPPED] No target service account provided. Remediation canceled for $VM_NAME.${NC}"
                continue
            fi

            echo -e "  ${YELLOW}[1/3] Stopping VM instance (Mandatory for changing identity)...${NC}"
            gcloud compute instances stop "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q

            # Giải pháp CIS khuyến nghị: Đổi hẳn sang Custom SA ít quyền hơn.
            # Gỡ bỏ hoàn toàn việc ẩn lỗi (&>/dev/null) để lộ log phân quyền nếu có trục trặc
            echo -e "  ${YELLOW}[2/3] Setting secure Custom Service Account (Removes scope restrictions)...${NC}"
            gcloud compute instances set-service-account "$VM_NAME" \
                --zone="$VM_ZONE" \
                --project="$PROJECT_ID" \
                --service-account="$TARGET_SECURE_SA" \
                --scopes=cloud-platform -q

            if [ $? -eq 0 ]; then
                echo -e "  ${GREEN}[SUCCESS] VM service identity updated successfully.${NC}"
                echo -e "  ${YELLOW}[3/3] Restarting VM instance back to operation...${NC}"
                gcloud compute instances start "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q
                echo -e "  ${GREEN}[REMEDIATION COMPLETE] VM $VM_NAME is now fully compliant!${NC}"
            else
                echo -e "  ${RED}[ERROR] Failed to modify service account configuration. Attempting restart...${NC}"
                gcloud compute instances start "$VM_NAME" --zone="$VM_ZONE" --project="$PROJECT_ID" -q
            fi
        else
            echo -e "  ${YELLOW}[SKIPPED] Manual remediation deferred. VM remains untouched to maintain uptime.${NC}"
        fi
    else
        echo -e "  ${GREEN}[OK] Secure Identity Configuration.${NC}"
    fi
    echo "--------------------------------------------------------------------------------"
done

# ==============================================================================
# FINAL CIS BENCHMARK VERDICT
# ==============================================================================
echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
if [ $VIOLATION_FOUND -eq 0 ]; then
    echo -e "${GREEN}[PASSED] Infrastructure verified. No production VMs are running with broad default API scopes.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] One or more active standalone VMs are configured with excessive API access scopes.${NC}"
    exit 1
fi