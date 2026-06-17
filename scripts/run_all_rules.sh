#!/bin/bash

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULE_SCRIPTS=("$SCRIPT_DIR"/rule-*.sh)

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

if [ ! -e "${RULE_SCRIPTS[0]}" ]; then
  echo "Không tìm thấy script rule nào trong $SCRIPT_DIR"
  exit 1
fi

RESULT_RULES=()
RESULT_STATUS=()
RESULT_CODES=()
RESULT_DURATION=()

TOTAL=0
PASSED=0
FAILED=0

echo "=== CHẠY TẤT CẢ RULES ==="
echo "Thư mục  : $SCRIPT_DIR"
echo "Số rules : ${#RULE_SCRIPTS[@]}"
echo

for RULE_SCRIPT in "${RULE_SCRIPTS[@]}"; do
  RULE_NAME="$(basename "$RULE_SCRIPT")"
  START_TIME=$(date +%s)

  echo -e "${CYAN}--- Running: $RULE_NAME ---${NC}"

  if bash "$RULE_SCRIPT"; then
    EXIT_CODE=0
    STATUS="PASS"
    PASSED=$((PASSED + 1))
  else
    EXIT_CODE=$?
    STATUS="FAIL"
    FAILED=$((FAILED + 1))
  fi

  END_TIME=$(date +%s)
  DURATION=$((END_TIME - START_TIME))

  RESULT_RULES+=("$RULE_NAME")
  RESULT_STATUS+=("$STATUS")
  RESULT_CODES+=("$EXIT_CODE")
  RESULT_DURATION+=("${DURATION}s")
  TOTAL=$((TOTAL + 1))

  echo
done

echo "=== BẢNG KẾT QUẢ TỔNG HỢP ==="
printf "%-42s %-10s %-10s %-10s\n" "RULE" "STATUS" "EXIT CODE" "DURATION"
printf '%0.s-' {1..78}
echo

for i in "${!RESULT_RULES[@]}"; do
  STATUS_COLOR="$GREEN"
  if [ "${RESULT_STATUS[$i]}" != "PASS" ]; then
    STATUS_COLOR="$RED"
  fi

  printf "${CYAN}%-42s${NC} ${STATUS_COLOR}%-10s${NC} %-10s %-10s\n" \
    "${RESULT_RULES[$i]}" \
    "${RESULT_STATUS[$i]}" \
    "${RESULT_CODES[$i]}" \
    "${RESULT_DURATION[$i]}"
done

printf '%0.s-' {1..78}
echo
printf "Tổng: %d | PASS: %d | FAIL: %d\n" "$TOTAL" "$PASSED" "$FAILED"

if [ "$FAILED" -eq 0 ]; then
  exit 0
fi

exit 1