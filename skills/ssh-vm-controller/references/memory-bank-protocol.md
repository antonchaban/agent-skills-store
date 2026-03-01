# Memory Bank — Shared Reading Protocol

All skills in this suite read from the same `.cline/` memory bank at session start.
This document defines the shared protocol so every skill behaves consistently
regardless of which LLM backend is being used.

---

## File Locations (relative to project root)

```
.cline/
├── memory-bank.md                          ← cross-session facts, changelog
├── activecontext.md                        ← current task in progress
├── progress.md                             ← task steps done/pending
└── ssh-sessions/
    └── session_YYYYMMDD_HHMMSS_<host>.md  ← per-session append-only log
```

---

## Read Order (always in this sequence)

1. `memory-bank.md` — environment facts, known hosts, historical notes
2. `activecontext.md` — what is being worked on right now
3. `progress.md` — what is done, what is pending
4. Most recent `ssh-sessions/session_*.md` — if resuming an active task

---

## What Each Skill Extracts

### ssh-vm-controller
- Jump server address, VM inventory, SSH username, inventory repo URL
- Previous session outcomes and known environment quirks
- Which VM was last used for current task

### log-analyzer
- Which commands were recently run (from latest session log)
- What errors were already investigated (avoid re-analyzing the same thing)
- Target VM and service names

### airgap-delivery-planner
- What artifacts exist and their versions (from memory-bank environment facts)
- Previous delivery attempts and their outcomes
- Target VM and transfer method used last time

### network-diagnostics
- Known topology (jump server, VM IPs, expected routes)
- Previously diagnosed issues and their resolutions
- Which layer was confirmed working last time

### patch-compliance-auditor
- Known package baseline location (if stored in memory-bank)
- When the last audit ran and its outcome
- Which VMs have been audited

### runbook-builder
- Full session log (primary input)
- Task context from activecontext.md for runbook title/purpose
- Progress steps for runbook structure

---

## Write Protocol

### During session — session log only
Every command → append to `.cline/ssh-sessions/session_<...>.md` immediately.

### At session end — memory bank update
Append a changelog entry to `memory-bank.md` with:
- Date, task summary, outcome
- Any **durable facts** worth knowing next session
- Pointer to session log file

### Never write to
- `activecontext.md` — user maintains this
- `progress.md` — user maintains this
- Any file outside `.cline/` unless explicitly asked

---

## Resuming a Session (new conversation / context reset)

When a new conversation starts mid-task:

1. Read all files per the Read Order above
2. Present a brief "Session Context Loaded" summary to user
3. Identify what was in progress and confirm before continuing
4. Do not re-run commands that are already in the session log as successful

---

## Sensitive Data Rules

- **Passwords** — never written to any file, ever
- **IPs and hostnames** — log freely, they are needed for resumability
- **SSH keys** — log key paths only, never key content
- **Tokens / secrets** — never written, treat same as passwords
