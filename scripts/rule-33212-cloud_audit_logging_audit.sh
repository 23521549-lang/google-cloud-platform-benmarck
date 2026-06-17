#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That Cloud Audit Logging Is Configured Properly
# Rule ID: 2.1 (Automated Audit & Immediate Smart Auto-Fix)
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Định nghĩa mã màu ANSI cho Terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== CIS AUTO-TOOLKIT: RULE 2.1 (CLOUD AUDIT LOGGING BASELINE) ===${NC}"
echo -e "Project ID : ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Fetching current IAM Project Policy..."

# Tải IAM policy hiện tại về file tạm dưới dạng YAML để phân tích
POLICY_FILE=$(mktemp /tmp/policy-XXXXXX.yaml)
gcloud projects get-iam-policy "$PROJECT_ID" --format="yaml" > "$POLICY_FILE" 2>&1
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to retrieve IAM policy for project ${PROJECT_ID}.${NC}"
    echo -e "Details: $(cat "$POLICY_FILE")"
    rm -f "$POLICY_FILE"
    exit 1
fi

echo "Step 2: Analyzing Data Access Audit Logs configuration..."

# Sử dụng một đoạn Python script ngắn tích hợp sẵn để phân tích cấu hình YAML một cách chính xác
VIOLATION_LOG=$(python3 - "$POLICY_FILE" << 'EOF'
import sys
import yaml

with open(sys.argv[1], 'r') as f:
    policy = yaml.safe_load(f)

audit_configs = policy.get('auditConfigs', [])
all_services_config = next((item for item in audit_configs if item.get('service') == 'allServices'), None)

if not all_services_config:
    print("VIOLATION: Missing allServices audit configuration entirely.")
    sys.exit(1)

log_configs = all_services_config.get('auditLogConfigs', [])
types_enabled = [cfg.get('logType') for cfg in log_configs if 'exemptedMembers' not in cfg]
has_exemptions = any('exemptedMembers' in cfg for cfg in log_configs)

missing = []
if 'DATA_READ' not in types_enabled: missing.append('DATA_READ')
if 'DATA_WRITE' not in types_enabled: missing.append('DATA_WRITE')

if missing:
    print(f"VIOLATION: Missing required log types: {', '.join(missing)}")
    sys.exit(1)
if has_exemptions:
    print("VIOLATION: Found 'exemptedMembers' in configuration. No users should be exempted.")
    sys.exit(1)

print("COMPLIANT")
sys.exit(0)
EOF
)

ANALYSIS_STATUS=$?

if [ $ANALYSIS_STATUS -eq 0 ]; then
    echo -e "${GREEN}[OK] Cloud Audit Logging is fully compliant with CIS parameters (allServices tracking DATA_READ & DATA_WRITE).${NC}"
    rm -f "$POLICY_FILE"
    
    echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
    echo -e "${GREEN}[PASSED] Infrastructure is tracking data activities securely without exemptions.${NC}"
    exit 0
fi

# Nếu phát hiện vi phạm, tiến hành Auto-Fix
echo -e "${RED}[VIOLATION] $VIOLATION_LOG${NC}"
echo -e "${YELLOW}➔ [AUTO-FIXING] Injecting CIS compliant Audit Logging baseline into IAM Policy...${NC}"

# Tạo file policy mới đã được vá lỗi thông qua Python để tránh phá vỡ cấu trúc YAML
FIXED_POLICY_FILE=$(mktemp /tmp/fixed_policy-XXXXXX.yaml)

python3 - "$POLICY_FILE" "$FIXED_POLICY_FILE" << 'EOF'
import sys
import yaml

with open(sys.argv[1], 'r') as f:
    policy = yaml.safe_load(f)

# Định nghĩa cấu hình allServices chuẩn theo CIS
cis_all_services = {
    'service': 'allServices',
    'auditLogConfigs': [
        {'logType': 'DATA_READ'},
        {'logType': 'DATA_WRITE'},
        {'logType': 'ADMIN_READ'}
    ]
}

audit_configs = policy.get('auditConfigs', [])

# Loại bỏ cấu hình allServices cũ nếu có để ghi đè cấu hình chuẩn sạch
audit_configs = [item for item in audit_configs if item.get('service') != 'allServices']
audit_configs.append(cis_all_services)

policy['auditConfigs'] = audit_configs

with open(sys.argv[2], 'w') as f:
    yaml.dump(policy, f, default_flow_style=False)
EOF

# Ghi đè policy mới lên Google Cloud Project
echo "Applying updated IAM Policy to the project..."
gcloud projects set-iam-policy "$PROJECT_ID" "$FIXED_POLICY_FILE" -q &>/dev/null
SET_POLICY_STATUS=$?

# Dọn dẹp file tạm
rm -f "$POLICY_FILE" "$FIXED_POLICY_FILE"

if [ $SET_POLICY_STATUS -eq 0 ]; then
    echo -e "${GREEN}[SUCCESS] IAM Audit Policy has been successfully remediated and enforced!${NC}"
    
    echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
    echo -e "${GREEN}[PASSED] Infrastructure is clean. All services are tracking traffic safely.${NC}"
    exit 0
else
    echo -e "${RED}[FAILED] Failed to update IAM Audit Policy. Please check if your account has 'Project Owner' or 'IAM Security Admin' role.${NC}"
    
    echo -e "\n=== FINAL CIS BENCHMARK VERDICT ==="
    echo -e "${RED}[FAILED] Auto-fix completed but policy update was rejected by Google Cloud API.${NC}"
    exit 1
fi