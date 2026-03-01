---
name: ssh-vm-controller
description: >
  Use this skill whenever the user needs to connect to a remote VM via SSH (including through a
  jump server/bastion host), run commands on VMs, execute Ansible playbooks, inspect infrastructure,
  or interact with any remote Linux host. Trigger when the user mentions: SSH, jump server, bastion,
  VM connection, Ansible controller, remote execution, infrastructure commands, or asks to
  "connect to", "run on", "check status of" any server or host. Also trigger when the user wants
  to view host inventory, select a target VM, or run non-destructive operational tasks remotely.
  This skill enforces a strict non-destructive command policy and persists all session state to
  disk using a file-based memory bank compatible with Cline and any LLM backend (BYOK-safe).
---

# SSH VM Controller Skill

A safe, audited SSH session manager. Connects to VMs via jump server, resolves hosts from a
GitLab Ansible inventory, executes non-destructive commands only, and persists full session
state to disk — model-agnostic, survives context resets.

---

## Memory Bank Architecture

All state lives in the project repo under `.cline/`:

```
<project-root>/
└── .cline/
    ├── memory-bank.md              ← persistent cross-session facts (changelog style)
    ├── activecontext.md            ← current task in progress (you maintain this)
    ├── progress.md                 ← task steps done/pending (you maintain this)
    └── ssh-sessions/
        └── session_YYYYMMDD_HHMMSS_<target>.md   ← append-only per-session log
```

**Never store passwords anywhere in these files.**
IPs, hostnames, jump server addresses — log freely.

---

## Step 0: Session Startup — Read State Before Anything Else

At the start of every session, before asking the user anything, read all three files in order:

### 0.1 Read `memory-bank.md`
```
Read: .cline/memory-bank.md
```
Extract:
- Known jump server addresses
- Known VM hostnames, IPs, and their roles (controller, app, db, etc.)
- GitLab inventory repo URL
- SSH username conventions used previously
- Any recurring issues or environment quirks noted

### 0.2 Read `activecontext.md`
```
Read: .cline/activecontext.md
```
Extract:
- What task is currently being worked on
- Which VM(s) are relevant to this task
- Any blockers or open questions from the last session

### 0.3 Read `progress.md`
```
Read: .cline/progress.md
```
Extract:
- What steps are already completed
- What steps are pending
- Whether we're resuming mid-task or starting fresh

### 0.4 Cross-reference and summarize to user

After reading all three, present a brief summary:

```
## Session Context Loaded

From memory-bank.md:
- Known jump server: <value or "not found">
- Known inventory repo: <value or "not found">
- Known VMs: <list or "none recorded">

From activecontext.md:
- Current task: <summary>
- Relevant target: <VM or "unclear">

From progress.md:
- Last completed step: <step>
- Next pending step: <step>

Resuming? [Yes — continuing "<task>" on <VM>] / [No — this looks like a new task]

Missing info I still need: <list only what's genuinely missing after reading all files>
```

Only ask for information that cannot be inferred from the three files.

---

## Step 1: Gather Any Missing Connection Info

If after reading the memory bank any of the following are still unknown, ask the user:

1. **Jump server address** — if not in memory-bank.md
2. **SSH username** — if not established previously
3. **Authentication method** — SSH key path, or password (never logged)
4. **GitLab inventory repo URL** — if not in memory-bank.md

Never assume or hallucinate values. If memory-bank.md has a value, use it and confirm:
> "I'll use jump server `bastion.internal` from memory bank — correct?"

---

## Step 2: Fetch Ansible Inventory

Use `scripts/fetch_inventory.sh` to clone the repo and parse host definitions:

```bash
bash .cline/../<skill-path>/scripts/fetch_inventory.sh <gitlab_repo_url> [branch]
```

Parse `inventory/hosts` (INI) or `inventory/hosts.yml` (YAML).

### Host Selection Rules

- **Ansible playbook execution** → default to `[controllers]` group
- **App/service checks** → select from appropriate group
- **Only auto-select if 100% certain** from inventory + task context
- **Otherwise: show the list, ask the user** — never guess

---

## Step 3: Establish SSH Connection

```bash
# Key-based (preferred)
ssh -i ~/.ssh/id_rsa -J <jump_user>@<jumpserver> <user>@<target_host>

# Password-based (never log the password)
sshpass -p '<password>' ssh -o StrictHostKeyChecking=no \
  -J <jump_user>@<jumpserver> <user>@<target_host>
```

If `StrictHostKeyChecking` is disabled, warn the user.
Verify connection succeeded before proceeding.

---

## Step 4: Non-Destructive Command Policy

### ✅ ALLOWED

```
ls, cat, less, head, tail, grep, awk, sed (read-only), find,
df, du, free, top, htop, ps, netstat, ss, ip, ping,
curl (GET only), wget --spider,
systemctl status, journalctl,
hostname, whoami, uptime, uname, env, printenv, echo, pwd,
ansible --version, ansible-playbook --check, ansible-inventory --list,
git status, git log, git diff
```

### ❌ FORBIDDEN — never execute without explicit user approval

```
rm, rmdir, dd, mkfs, fdisk, parted, shred,
systemctl stop/disable/mask, kill, killall, pkill,
iptables -F / -D, ufw disable,
passwd, userdel, groupdel,
DROP / DELETE / TRUNCATE (SQL),
ansible-playbook (live run — requires explicit approval each time),
> (overwrite redirect), | rm, xargs rm
```

If asked to run a forbidden command: refuse, explain, suggest safe alternative.

---

## Step 5: Session Log — Write to Disk After Every Command

Every executed command must be appended to the session log file immediately after execution.
Do not batch writes. Write after each command.

### Session log file path:
```
.cline/ssh-sessions/session_<YYYYMMDD_HHMMSS>_<target-hostname>.md
```
Create this file at session start if it doesn't exist.

### Session log format:

```markdown
# SSH Session Log
- Started: <ISO timestamp>
- Jump server: <hostname>
- Target VM: <hostname> (<IP>)
- User: <username>
- Inventory repo: <gitlab url>
- Task context: <one-line summary from activecontext.md>

## Commands

### [HH:MM:SS] <command>
**Result**: <ok / error / partial>
**Output summary**: <1-3 lines — key facts only, not raw dump>
**Notes**: <anything worth flagging — unexpected output, warnings, etc.>

---

### [HH:MM:SS] <next command>
...

## Session End
- Ended: <ISO timestamp>
- Commands executed: <count>
- Outcome: <completed / interrupted / failed>
- Next steps: <what should happen next session>
```

### What to log:
- ✅ Every command, even read-only ones
- ✅ Result summary (not full raw output — keep it token-efficient)
- ✅ Errors encountered and whether they were resolved
- ✅ Which playbooks ran and their PLAY RECAP summary
- ❌ Never log passwords
- ❌ Never paste full command output verbatim — summarize

---

## Step 6: Update `memory-bank.md` at Session End

At the end of each session (or if the user says "wrap up"), append a changelog entry to `memory-bank.md`:

```markdown
## <YYYY-MM-DD> — <one-line session summary>

- **Task**: <what was being worked on>
- **Target VMs**: <hostnames used>
- **Outcome**: <completed / partial / blocked>
- **Key findings**: <anything that should be remembered long-term>
  - e.g. "controller-01 has Ansible 2.14 installed, not 2.15"
  - e.g. "inventory uses YAML format, not INI"
  - e.g. "sshpass not available on jump server — use key auth only"
- **Session log**: `.cline/ssh-sessions/session_<filename>.md`
- **Next session should**: <concrete next step>
```

This is the **changelog layer** — facts worth knowing in future sessions, not raw command history.
Raw command history lives in the session log file.

---

## Step 7: Ansible Playbook Execution

1. Confirm playbook path exists: `ls playbooks/`
2. Always run `--check` (dry-run) first unless user explicitly says otherwise
3. Show dry-run output, ask for confirmation before live run
4. After live run: capture PLAY RECAP, write to session log, pass to **log-analyzer skill** if `failed > 0`

```bash
# Dry run
ansible-playbook -i inventory/hosts playbooks/<name>.yml --check

# Live run (only after explicit confirmation)
ansible-playbook -i inventory/hosts playbooks/<name>.yml
```

---

## Step 8: Context Window Pressure — Compaction

If the conversation is getting very long and context may be filling up:

1. Write current session log to disk immediately (flush)
2. Append a mid-session entry to `memory-bank.md` with current state
3. Tell the user: "Session state saved to `.cline/ssh-sessions/<file>`. Safe to start a new conversation and resume."

The new conversation will reload from the files in Step 0 — no state lost.

---

## Error Handling

- SSH fails → report exact error, suggest checking jump server / firewall / credentials
- Inventory not found → report paths checked, ask user to confirm repo structure
- Long command output → summarize in session log, pass to **log-analyzer skill**
- Never retry a failed command more than once without asking

---

## File Initialization

If `.cline/` or any required file doesn't exist yet, create them:

```bash
mkdir -p .cline/ssh-sessions

# Create memory-bank.md stub if missing
cat > .cline/memory-bank.md << 'EOF'
# SSH Memory Bank

## Environment Facts
<!-- Add known jump servers, VM hostnames, inventory repos, SSH conventions here -->

## Session Changelog
<!-- Append a new entry after each session -->
EOF
```

Ask the user to confirm the project root before creating any files.