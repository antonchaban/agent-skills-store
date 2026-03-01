#!/usr/bin/env bash
# fetch_inventory.sh
# Clones or pulls a GitLab Ansible inventory repo and prints host list
# Usage: ./fetch_inventory.sh <gitlab_repo_url> [branch]

set -euo pipefail

REPO_URL="${1:-}"
BRANCH="${2:-main}"
WORK_DIR="/tmp/ansible-inventory-$$"

if [[ -z "$REPO_URL" ]]; then
  echo "Usage: $0 <gitlab_repo_url> [branch]" >&2
  exit 1
fi

echo "[INFO] Cloning inventory from: $REPO_URL (branch: $BRANCH)"
git clone --depth=1 --branch "$BRANCH" "$REPO_URL" "$WORK_DIR" 2>&1

# Try common inventory file locations
INVENTORY_PATHS=(
  "$WORK_DIR/inventory/hosts"
  "$WORK_DIR/inventory/hosts.yml"
  "$WORK_DIR/inventory/hosts.yaml"
  "$WORK_DIR/hosts"
  "$WORK_DIR/hosts.yml"
)

FOUND=""
for path in "${INVENTORY_PATHS[@]}"; do
  if [[ -f "$path" ]]; then
    FOUND="$path"
    break
  fi
done

if [[ -z "$FOUND" ]]; then
  echo "[ERROR] No inventory file found. Checked paths:" >&2
  printf '  %s\n' "${INVENTORY_PATHS[@]}" >&2
  echo "[INFO] Repository contents:" >&2
  find "$WORK_DIR" -maxdepth 3 -type f | head -40 >&2
  rm -rf "$WORK_DIR"
  exit 1
fi

echo "[INFO] Found inventory: $FOUND"
echo "---"
cat "$FOUND"
echo "---"

# Cleanup
rm -rf "$WORK_DIR"
