#!/usr/bin/env bash
# generate_runbook_template.sh
# Generates a blank runbook template when no session history is available
# Usage: ./generate_runbook_template.sh <workflow_type> <target_env> <output_dir>
#
# workflow_type: setup | deployment | troubleshooting | maintenance | audit | delivery

set -euo pipefail

WORKFLOW="${1:-general}"
TARGET="${2:-unknown-env}"
OUTPUT_DIR="${3:-.}"
DATE=$(date +%Y%m%d)
FILENAME="${OUTPUT_DIR}/runbook_${WORKFLOW}_${TARGET}_${DATE}.md"

cat > "$FILENAME" <<EOF
# Runbook: ${WORKFLOW^} — ${TARGET}

**Environment**: ${TARGET}
**Purpose**: <describe what this runbook accomplishes>
**Author**: <your name>
**Last verified**: ${DATE}
**Estimated duration**: <e.g., 15 minutes>

---

## Prerequisites

- Access to jump server: \`<jumpserver_address>\`
- SSH access to: \`<target_vm_hostname>\`
- Required files / artifacts: <list any>
- Ansible inventory: \`<gitlab_repo_url>\`

---

## Steps

### Step 1: Connect to Target VM

**Purpose**: Establish SSH session via jump server

\`\`\`bash
ssh -J <jumpuser>@<jumpserver> <user>@<target_vm>
\`\`\`

**Expected output**: Shell prompt on target VM

**If this fails**: Verify jump server connectivity with \`ping <jumpserver>\`

---

### Step 2: <Action title>

**Purpose**: <why this step is needed>

\`\`\`bash
<command here>
\`\`\`

**Expected output**:
\`\`\`
<expected output>
\`\`\`

**If this fails**: <troubleshooting note>

---

### Step 3: Verify

**Purpose**: Confirm the operation completed successfully

\`\`\`bash
<verification command>
\`\`\`

**Expected state**: <describe success>

---

## Rollback

<describe how to undo changes, or state "non-destructive — no rollback required">

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| <symptom> | <cause> | <fix> |

---

## Notes

- <environment-specific notes>
- Review all commands before executing in production
EOF

echo "[OK] Runbook template created: $FILENAME"
