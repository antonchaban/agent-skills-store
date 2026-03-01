#!/usr/bin/env bash
# compare_baseline.sh
# Compares installed packages against a baseline file
# Usage: ./compare_baseline.sh <baseline_file> [installed_packages_file]
#
# Baseline file format (one per line):
#   package_name required_version_or_prefix
#   e.g.: nginx 1.22
#         python3 3.9
#         openssl 3.0

set -euo pipefail

BASELINE="${1:-}"
INSTALLED_FILE="${2:-}"

if [[ -z "$BASELINE" ]]; then
  echo "Usage: $0 <baseline_file> [installed_packages_dump]" >&2
  echo "  baseline_file: each line = 'package_name min_version'" >&2
  exit 1
fi

if [[ ! -f "$BASELINE" ]]; then
  echo "[ERROR] Baseline file not found: $BASELINE" >&2
  exit 1
fi

# Detect OS and collect installed packages if not provided
if [[ -z "$INSTALLED_FILE" ]]; then
  TMP_PKG=$(mktemp)
  if command -v rpm &>/dev/null; then
    rpm -qa --queryformat '%{NAME} %{VERSION}-%{RELEASE}\n' | sort > "$TMP_PKG"
  elif command -v dpkg-query &>/dev/null; then
    dpkg-query -W -f='${Package} ${Version}\n' | sort > "$TMP_PKG"
  else
    echo "[ERROR] No supported package manager found (rpm/dpkg)" >&2
    exit 1
  fi
  INSTALLED_FILE="$TMP_PKG"
fi

echo "============================================"
echo " Baseline Compliance Check"
echo " Baseline: $BASELINE"
echo " Date: $(date -u)"
echo "============================================"
echo ""
printf "%-30s %-20s %-25s %s\n" "PACKAGE" "REQUIRED" "INSTALLED" "STATUS"
printf "%-30s %-20s %-25s %s\n" "-------" "--------" "---------" "------"

PASS=0; FAIL=0; MISSING=0

while IFS=' ' read -r pkg required_ver; do
  [[ -z "$pkg" || "$pkg" == \#* ]] && continue

  installed_line=$(grep -i "^${pkg} " "$INSTALLED_FILE" | head -1 || true)

  if [[ -z "$installed_line" ]]; then
    printf "%-30s %-20s %-25s %s\n" "$pkg" "$required_ver" "NOT INSTALLED" "❌ MISSING"
    ((MISSING++))
    continue
  fi

  installed_ver=$(echo "$installed_line" | awk '{print $2}')

  # Simple prefix version check
  if echo "$installed_ver" | grep -q "^${required_ver}"; then
    printf "%-30s %-20s %-25s %s\n" "$pkg" "$required_ver" "$installed_ver" "✅ OK"
    ((PASS++))
  else
    printf "%-30s %-20s %-25s %s\n" "$pkg" "$required_ver" "$installed_ver" "⚠️  MISMATCH"
    ((FAIL++))
  fi
done < "$BASELINE"

echo ""
echo "============================================"
echo " Results: ✅ $PASS OK | ⚠️  $FAIL mismatch | ❌ $MISSING missing"
echo "============================================"

[[ -n "${TMP_PKG:-}" ]] && rm -f "$TMP_PKG"

# Exit non-zero if any failures
[[ $FAIL -eq 0 && $MISSING -eq 0 ]]
