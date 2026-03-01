#!/usr/bin/env bash
# prepare_delivery.sh
# Packages artifacts for air-gap transfer, generates checksums and manifest
# Usage: ./prepare_delivery.sh <output_dir> <artifact1> [artifact2] ...

set -euo pipefail

OUTPUT_DIR="${1:-}"
shift
ARTIFACTS=("$@")
DATE=$(date +%Y%m%d_%H%M%S)
BUNDLE_NAME="delivery_${DATE}"
STAGING="${OUTPUT_DIR}/${BUNDLE_NAME}"

if [[ -z "$OUTPUT_DIR" || ${#ARTIFACTS[@]} -eq 0 ]]; then
  echo "Usage: $0 <output_dir> <artifact1> [artifact2] ..." >&2
  exit 1
fi

mkdir -p "$STAGING"
echo "[INFO] Staging delivery bundle: $STAGING"

# Copy artifacts
for artifact in "${ARTIFACTS[@]}"; do
  if [[ ! -e "$artifact" ]]; then
    echo "[ERROR] Artifact not found: $artifact" >&2
    exit 1
  fi
  cp -r "$artifact" "$STAGING/"
  echo "[OK] Copied: $artifact"
done

# Generate checksums
cd "$STAGING"
sha256sum * > "../${BUNDLE_NAME}.sha256"
echo "[OK] Checksums written: ${OUTPUT_DIR}/${BUNDLE_NAME}.sha256"

# Generate manifest
cat > "../${BUNDLE_NAME}.manifest" <<EOF
delivery_id: ${BUNDLE_NAME}
created: $(date -u +"%Y-%m-%dT%H:%M:%SZ")
artifacts:
$(for f in *; do echo "  - name: $f"; echo "    size: $(du -sh "$f" | cut -f1)"; done)
EOF
echo "[OK] Manifest written: ${OUTPUT_DIR}/${BUNDLE_NAME}.manifest"

# Create tarball
cd "$OUTPUT_DIR"
tar czf "${BUNDLE_NAME}.tar.gz" "${BUNDLE_NAME}/"
echo "[OK] Bundle tarball: ${OUTPUT_DIR}/${BUNDLE_NAME}.tar.gz"
sha256sum "${BUNDLE_NAME}.tar.gz" >> "${BUNDLE_NAME}.sha256"

echo ""
echo "=== Delivery Bundle Ready ==="
echo "  Bundle:    ${OUTPUT_DIR}/${BUNDLE_NAME}.tar.gz"
echo "  Checksums: ${OUTPUT_DIR}/${BUNDLE_NAME}.sha256"
echo "  Manifest:  ${OUTPUT_DIR}/${BUNDLE_NAME}.manifest"
echo ""
echo "Transfer command (example):"
echo "  scp -J <jumpuser>@<jumpserver> ${OUTPUT_DIR}/${BUNDLE_NAME}.tar.gz ${OUTPUT_DIR}/${BUNDLE_NAME}.sha256 <user>@<target>:/tmp/delivery/"
