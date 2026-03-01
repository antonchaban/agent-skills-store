---
name: airgap-delivery-planner
description: >
  Use this skill during development and testing stages when the developer needs to deliver updates,
  artifacts, or changes into an air-gapped environment. Trigger this skill when the user mentions:
  "deliver to air-gap", "transfer update", "push to isolated env", "sync to prod", "prepare package
  for offline", "bundle for transfer", "ship to closed network", or when they ask how to get
  anything (code, images, packages, configs) from a connected dev environment into a network-isolated
  one. This skill reads the ssh-vm-controller memory bank and current task context to propose a
  complete transfer plan — then ALWAYS waits for explicit developer approval before any execution.
  Never auto-execute. Never assume. Always propose first.
---

# Air-Gap Delivery Planner

A cautious, context-aware delivery skill for transferring artifacts from development environments
into air-gapped infrastructure. Reads session context, proposes a plan, and gates all execution
behind explicit developer approval.

---

## Core Principle: Propose → Confirm → Execute

```
NEVER execute without a confirmed plan.
NEVER assume the transfer mechanism.
NEVER skip checksum verification.
ALWAYS read memory bank before proposing.
ALWAYS surface what you're uncertain about.
```

---

## Step 1: Read Context from Memory Bank

Before doing anything, check the **ssh-vm-controller Memory Bank** from the current session.
Extract:

- Target VM hostname and IP
- Environment type (controller, app server, etc.)
- What commands were recently run (what's the current task?)
- Any failed steps that indicate what needs updating
- Inventory group the VM belongs to

If no memory bank exists yet, ask the developer:
1. What is the target environment? (hostname / group)
2. What are you trying to deliver? (be specific)
3. Is this a first-time deployment or an update to something existing?

---

## Step 2: Identify Delivery Artifacts

Based on memory bank context and the current task, determine what needs to be transferred.
**Always confirm your interpretation with the developer before continuing.**

### Artifact type detection:

| If the task involved... | Likely artifact type |
|------------------------|---------------------|
| Ansible playbook changes | `.yml` files, roles, `requirements.yml` |
| Container/Docker work | Image tarball (`.tar.gz` via `docker save`) |
| Python app / scripts | Wheel files, `.tar.gz`, or venv snapshot |
| RPM/DEB packages | Package files + repo metadata |
| Config changes | Specific files with checksums |
| Binary tools | Tarball + signature file |

### Proposed artifact list format:

```
## Delivery Artifacts (PROPOSED — awaiting your confirmation)

1. TYPE: Ansible playbook update
   FILES: playbooks/site.yml, roles/app_deploy/
   SOURCE: local dev repo @ /path/to/repo
   REASON: Recent changes detected in memory bank (playbook run failed at task X)

2. TYPE: Container image
   IMAGE: myapp:v1.4.2
   PACK CMD: docker save myapp:v1.4.2 | gzip > myapp-v1.4.2.tar.gz
   SIZE: ~estimated from image layers~
   REASON: Task context references image update

⚠️ UNCERTAIN ABOUT: [list anything you're not sure of]
```

---

## Step 3: Propose Transfer Plan

Once artifact list is confirmed, generate a full transfer plan. Present it clearly before any execution.

### Plan template:

```
## Transfer Plan — REVIEW REQUIRED

Target: <hostname> (<IP>) via jump server <jumpserver>
Environment: <air-gapped / isolated network>
Transfer method: <SCP/SFTP to staging → manual to target | USB bundle | Nexus push>

─────────────────────────────────────────────
STEP 1: Package artifacts (on dev machine)
  CMD: <exact command>
  OUTPUT: <file path and expected size>

STEP 2: Generate checksums
  CMD: sha256sum <files> > delivery-<date>.sha256

STEP 3: Transfer to staging / jump zone
  CMD: scp -J <jumpserver> <files> <user>@<target>:/tmp/delivery/

STEP 4: Verify checksums on target
  CMD: sha256sum -c /tmp/delivery/delivery-<date>.sha256

STEP 5: Deploy / install artifact
  CMD: <deployment command — ansible-playbook / docker load / rpm -i / etc.>

STEP 6: Verify deployment
  CMD: <non-destructive verification command>
─────────────────────────────────────────────

⚠️  CONFIRM BEFORE I PROCEED:
[ ] Artifact list is correct
[ ] Target VM is correct
[ ] Transfer path/method is correct
[ ] You are ready for me to execute Step 1

Type "approved" or correct anything above.
```

**Do not proceed past this point until developer responds with explicit approval.**

---

## Step 4: Execute Approved Plan (Step by Step)

After approval, execute one step at a time. After each step:
- Report the result
- Add the command to the **memory bank**
- Ask: "Step N complete. Proceed to Step N+1?"

### Memory bank entry format for delivery:
```
[DELIVERY] Step N: `<command>` → <result> (checksum: <hash if applicable>)
```

---

## Step 5: Verification Gate

**Never mark a delivery as complete without verification.**

Minimum verification after any delivery:

```bash
# Ansible: dry-run on target
ansible-playbook -i inventory/hosts <playbook>.yml --check

# Container image: confirm loaded
docker images | grep <image_name>

# Package: confirm installed
rpm -q <package> OR dpkg -l <package>

# Config file: confirm checksum matches
sha256sum /path/to/deployed/file
```

Report pass/fail clearly. If verification fails → stop and report, do not retry automatically.

---

## Delivery Checklist (auto-generated after completion)

```
## Delivery Report — <date>

Developer: <from context>
Target: <hostname>
Environment: air-gapped

Artifacts delivered:
  ✅/❌ <artifact 1> — checksum: <hash>
  ✅/❌ <artifact 2> — checksum: <hash>

Steps executed:
  1. ✅ Packaged artifacts
  2. ✅ Checksums generated
  3. ✅ Transferred via SCP
  4. ✅/❌ Checksums verified on target
  5. ✅/❌ Deployed
  6. ✅/❌ Verified

Notes: <anything unusual observed>
```

---

## Hard Rules

- **Never delete or overwrite** existing files on target without explicit confirmation
- **Never skip checksum verification** — air-gap transfers are prone to corruption
- **Always use `/tmp/delivery/` as staging dir** on target, never deploy directly from /tmp root
- **Log every delivered artifact** to the session memory bank
- If transfer method is unknown → **ask, never guess**
- If target disk space is uncertain → check with `df -h` before transferring

---

## Session Startup — Read Memory Bank First

Before proposing any delivery plan, read in order:

1. `.cline/memory-bank.md` — known VMs, previous delivery outcomes, transfer methods used
2. `.cline/activecontext.md` — what is being delivered and why
3. `.cline/progress.md` — which delivery steps are already done
4. Latest `.cline/ssh-sessions/session_*.md` — what commands confirmed the artifact state

Extract from these files:
- What artifact(s) are being delivered (type, version, path)
- Target VM and transfer method used previously
- Whether a previous delivery attempt was partial (resume vs fresh start)
- Any checksum files already generated

Only ask the user to fill gaps that genuinely cannot be inferred.

## Memory Bank Writes

After each delivery step, append to the active session log:
```
[DELIVERY HH:MM] Step N: <action> → <result> (checksum: <sha256 if applicable>)
```

At delivery completion, append to `memory-bank.md`:
```
## <date> — Delivery: <artifact> to <target>
- Artifact: <name and version>
- Method: <scp/sftp/usb>
- Checksum: <sha256>
- Outcome: success / partial / failed
- Session log: .cline/ssh-sessions/<file>
```