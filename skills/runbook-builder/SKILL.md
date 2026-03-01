---
name: runbook-builder
description: >
  Use this skill to automatically generate a structured runbook from SSH session activity.
  Trigger when the user asks to "generate a runbook", "document what we did", "create a procedure
  from this session", "save these steps", "write up the process", "turn this into a playbook guide",
  "make this repeatable", or at the end of any SSH session where meaningful operational work was done.
  Also trigger proactively when the ssh-vm-controller memory bank contains 5 or more executed commands
  that form a coherent workflow. Reads the session memory bank entirely — no additional SSH calls needed.
  Outputs a clean, ready-to-use Markdown runbook file.
---

# Runbook Builder Skill

Transforms ssh-vm-controller session history into a clean, structured, repeatable runbook.
Reads entirely from the memory bank — zero additional SSH calls required.

---

## Step 1: Read the Memory Bank

Pull the full **ssh-vm-controller Memory Bank** from the current session. Extract:

- Session metadata (date, target VM, user, jump server)
- All executed commands in order with their results
- Any errors encountered and how they were resolved
- Ansible playbook runs and their outcomes
- Delivery actions (from airgap-delivery-planner if present)

If the memory bank is empty or has fewer than 3 commands → tell the user there's not enough
session history yet and offer to generate a runbook template instead.

---

## Step 2: Identify the Workflow Type

Classify the session into one or more workflow types:

| Workflow | Indicators in memory bank |
|----------|--------------------------|
| **Initial Setup** | First-time commands, package installs, user creation |
| **Deployment** | Ansible playbook runs, `changed=` in recap |
| **Troubleshooting** | Error patterns, retries, log checks |
| **Maintenance** | Service restarts, config changes, cert rotation |
| **Audit / Inspection** | Read-only, status checks, compliance commands |
| **Delivery** | SCP transfers, checksum verification, docker load |

The workflow type shapes the runbook structure and tone.

---

## Step 3: Infer Intent from Commands

For each command in the memory bank, extract:

1. **What it did** (the human-readable purpose, not just the raw command)
2. **Why it was needed** (context from surrounding commands)
3. **What success looks like** (from the captured output)
4. **Any gotchas** (errors encountered, retries, workarounds used)

Example transformation:
```
# Memory bank raw:
[14:23] `ansible-playbook -i inventory/hosts playbooks/app_deploy.yml --check` → FAILED task: "Start app service"

# Becomes in runbook:
## Step 4: Deploy Application
Run the deployment playbook in check mode first to validate changes.
**Command**: ansible-playbook -i inventory/hosts playbooks/app_deploy.yml --check
**Expected**: All tasks OK or changed, no failures
**Known issue**: If "Start app service" fails, verify the app binary exists at /opt/app/bin/app
```

---

## Step 4: Generate Runbook Document

Produce a complete Markdown runbook using this structure:

```markdown
# Runbook: <inferred title from session activity>

**Environment**: <target VM group / hostname>
**Purpose**: <1-2 sentence description of what this runbook accomplishes>
**Author**: Generated from session on <date>
**Last verified**: <session date>
**Estimated duration**: <inferred from session length>

---

## Prerequisites

- Access to jump server: `<jumpserver address>`
- SSH access to: `<target VM(s)>`
- Required files / artifacts: <list any files transferred or used>
- Ansible inventory: `<repo URL if known>`

---

## Steps

### Step 1: <Action title>

**Purpose**: <why this step exists>

```bash
<exact command from memory bank>
```

**Expected output**:
```
<captured output summary or description>
```

**If this fails**: <error observed in session + what fixed it, or "no errors observed">

---

### Step 2: <Action title>
...

---

## Verification

After completing all steps, verify with:

```bash
<verification commands from session>
```

**Expected state**: <what success looks like>

---

## Rollback

<If any reversible steps were taken, document how to undo them>
<If all steps were read-only/audit: "All steps in this runbook are non-destructive — no rollback required">

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| <error from session> | <inferred cause> | <what resolved it> |

---

## Notes

- <Any observations, warnings, or environment-specific details>
- Generated automatically from session memory bank — review before using in production
```

---

## Step 5: Save and Present

Save the runbook as:
```
runbook_<workflow_type>_<target_vm>_<YYYYMMDD>.md
```

Offer to also:
- Export as a `.docx` (trigger docx skill)
- Convert into an Ansible playbook stub if the session was a deployment
- Add it to the GitLab repo in a `runbooks/` directory (via airgap-delivery-planner)

---

## Quality Rules

- **Every step must have an exact command** — no "run the usual command" vagueness
- **Every step must have expected output** — even if it's just "exit code 0"
- **Errors encountered in the session become troubleshooting entries** — don't omit them
- **Inferred intent must be reasonable** — if you're not sure why a command was run, say "purpose unclear — review before using" rather than guessing
- **Never invent steps** that weren't in the memory bank
- **Flag any gaps** — if a step seems incomplete (command ran but output wasn't captured), note it explicitly
- Keep commands **copy-pasteable** — no pseudo-syntax, no placeholders unless marked with `<angle brackets>`

---

## Session Startup — Primary Input Sources

Runbook builder reads MORE context than other skills because it needs the full picture:

1. `.cline/memory-bank.md` — environment facts for Prerequisites section
2. `.cline/activecontext.md` — task title and purpose for runbook header
3. `.cline/progress.md` — step structure to scaffold runbook sections
4. **All** `.cline/ssh-sessions/session_*.md` files relevant to this task — primary source of commands

When multiple session files exist for the same task (multi-session work), merge them
chronologically into a single runbook — de-duplicate repeated commands, note which
session each phase came from.

## Memory Bank Writes

After generating a runbook, append to `memory-bank.md`:
```
## <date> — Runbook generated: <title>
- Covers: <task summary>
- Sessions included: <list of session log files>
- Output file: <runbook filename>
- Steps documented: <count>
```

Save the runbook itself to:
```
.cline/runbooks/runbook_<workflow>_<target>_<YYYYMMDD>.md
```