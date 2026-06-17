#!/bin/bash

# ==============================================================================
# CIS Benchmark Rule: Ensure That the Default Network Does Not Exist in a Project (Automated)
# Rule ID: 3.3.2.1
# Project ID: project-3a51a40b-8c9e-4126-804
# ==============================================================================

PROJECT_ID="project-3a51a40b-8c9e-4126-804"

# Define ANSI color codes for clean terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

# Function to display remediation instructions based on CIS guidelines
show_remediation() {
    echo -e "\n--------------------------------------------------------------------------------"
    echo -e "${YELLOW}➔ REMEDIATION STEPS:${NC}"
    echo -e "1. Back up or migrate any active resources (VMs, Load Balancers) out of the 'default' network."
    echo -e "2. Run the following command to delete the insecure default network:"
    echo -e "   ${YELLOW}gcloud compute networks delete default --project=\"$PROJECT_ID\"${NC}"
    echo -e "3. (Optional) Create a new secure custom VPC network if needed:"
    echo -e "   ${YELLOW}gcloud compute networks create <NETWORK_NAME> --subnet-mode=custom --project=\"$PROJECT_ID\"${NC}"
    echo -e "4. Best Practice: Enable Organization Policy 'Skip default network creation' to prevent this globally."
    echo -e "--------------------------------------------------------------------------------"
}

echo -e "${YELLOW}=== CIS AUDIT: CHECKING RULE 3.3.2.1 (DEFAULT VPC NETWORK) ===${NC}"
echo -e "Project ID: ${YELLOW}$PROJECT_ID${NC}\n"

echo "Step 1: Connecting to the project and listing VPC networks..."

# Fetch the network list and handle authentication/permission errors safely
NETWORKS_LIST=$(gcloud compute networks list --project="$PROJECT_ID" --format="value(name)" 2>&1)
GCLOUD_STATUS=$?

if [ $GCLOUD_STATUS -ne 0 ]; then
    echo -e "${RED}[ERROR] Failed to connect to the project or retrieve network configurations.${NC}"
    echo -e "Google API Error details: $NETWORKS_LIST"
    exit 1
fi

echo "Step 2: Analyzing VPC network names..."

# Check if 'default' network exists in the retrieved list
if echo "$NETWORKS_LIST" | grep -q -w "default"; then
    echo -e "${RED}[FAILED] Security Risk Found! The 'default' VPC network still exists in this project.${NC}"
    echo -e "${RED}Rationale: It contains insecure open firewall rules (SSH, RDP, ICMP, Internal) without audit logs.${NC}"
    show_remediation
    exit 1
else
    echo -e "${GREEN}[PASSED] Great! The 'default' VPC network does not exist in this project.${NC}"
    exit 0
fi