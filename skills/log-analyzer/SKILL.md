---
name: log-analyzer
description: >
  Use this skill to analyze logs from CLI commands executed via SSH on remote VMs, especially after the ssh-vm-controller skill
  has run commands or Ansible playbooks. Trigger this skill when the user asks to "check logs", "analyze output", "what went wrong",
  "show errors", "debug the run", "check journal", or when any remote command produces long or error-containing output.
  This skill uses token-efficient log fetching strategies: tail, grep, awk — fetching only what is needed, escalating only if required.
  Always use this skill before dumping raw log files into context.
---

# Log Analyzer Skill

Token-efficient log analysis for CLI command output and system logs from remote VMs. Fetch only what you need — escalate if more context is required.

---

## Core Principle: Progressive Fetching

**Never fetch full log files.** Always start with the smallest useful slice and escalate only if needed.

```
Level 1 → tail 100 + grep errors     (default start)
Level 2 → tail 300 + broader grep    (if Level 1 insufficient)
Level 3 → awk time-windowed slice    (if specific time range needed)
Level 4 → targeted full section      (last resort, specific lines only)
```

---

## Step 1: Identify Log Source

Determine what type of log to fetch based on the task context:

| Source | Command |
|--------|---------|
| Ansible playbook output | Captured directly from the playbook run |
| systemd service | `journalctl -u <service> -n 100 --no-pager` |
| Application log file | `tail -n 100 /var/log/<app>/<file>.log` |
| Syslog / kernel | `tail -n 100 /var/log/syslog` or `journalctl -n 100` |
| Auth / SSH | `tail -n 100 /var/log/auth.log` |
| Custom path | Ask user if path is unknown |

---

## Step 2: Level 1 — Tail + Error Grep (Default)

Always start here. Fetch last 100 lines, filter for errors:

```bash
# For log files:
tail -n 100 /var/log/<app>/app.log | grep -iE "(error|fail|fatal|critical|exception|traceback|denied|refused|timeout)"

# For journald:
journalctl -u <service> -n 100 --no-pager | grep -iE "(error|fail|fatal|critical)"

# For Ansible output (already in memory — parse directly):
# Look for: "fatal:", "FAILED!", "ERROR!", "unreachable"
```

**Analyze the filtered output.** If errors are found and provide enough context → report findings, done.

---

## Step 3: Level 2 — Expand Scope (if Level 1 insufficient)

If errors are found but context is missing (e.g., what triggered the error):

```bash
# Fetch more lines around the error
tail -n 300 /var/log/<app>/app.log | grep -iE "(error|fail|warn|critical)" | tail -n 50

# Or get surrounding context with grep -C
tail -n 300 /var/log/<app>/app.log | grep -C 5 -iE "(error|fatal)"
```

---

## Step 4: Level 3 — Time-Windowed Fetch (if time range is known)

If you know when the failure occurred (e.g., from Ansible playbook timestamp):

```bash
# journald time window
journalctl -u <service> --since "2024-01-15 14:00:00" --until "2024-01-15 14:30:00" --no-pager

# awk time filter on log files (adjust timestamp format as needed)
awk '/2024-01-15 14:[0-9][0-9]/' /var/log/<app>/app.log | grep -iE "(error|fail)"
```

---

## Step 5: Level 4 — Targeted Line Range (last resort)

Only if a specific section is needed (e.g., exact line numbers from a previous grep):

```bash
# Extract specific line range
sed -n '450,520p' /var/log/<app>/app.log

# Or use awk
awk 'NR>=450 && NR<=520' /var/log/<app>/app.log
```

---

## Ansible Playbook Output Analysis

When analyzing Ansible output already captured in the session:

### Look for these patterns (in order of severity):

```
CRITICAL → "fatal:", "UNREACHABLE!", task with "failed=1"
ERROR    → "ERROR!", "error:", non-zero return codes
WARNING  → "FAILED - RETRYING", "WARNING:", deprecation notices
INFO     → "changed=", "ok=", recap summary
```

### Parse the PLAY RECAP:

```
PLAY RECAP ****
hostname   : ok=5  changed=2  unreachable=0  failed=1  skipped=0
                                                         ^^^^^^^
                                                         This matters
```

Report: total tasks, failed tasks, which task failed, the error message, and suggested fix.

---

## Output Format

Always report findings as:

```
## Log Analysis Summary

**Source**: <log file or service>
**Fetch method**: tail -n 100 + grep (Level 1)
**Lines analyzed**: ~100 of ~45,000 total

### Errors Found (N)
1. [ERROR] <timestamp> — <error message>
   Context: <1-2 lines of surrounding context>
   Likely cause: <brief diagnosis>

### Warnings Found (N)
...

### Recommendation
<what to do next>
```

---

## Token Efficiency Rules

1. **Never paste raw log files** into the response — always summarize
2. **Cap reported errors at 10** — if more exist, note "X more similar errors truncated"
3. **Deduplicate**: if the same error repeats, show it once with count: `[x47]`
4. **Only escalate** to next fetch level if current level is genuinely insufficient
5. **Report the fetch command used** so the user can reproduce it

---

## Integration with ssh-vm-controller

This skill receives log context from the ssh-vm-controller skill. When called:

1. Check the **ssh-vm-controller Memory Bank** for the last executed command and its output
2. If output was already captured → analyze it directly (no additional SSH fetch needed)
3. If output was truncated or missing → use SSH connection details from memory bank to fetch logs
4. Reference the command from the memory bank in your analysis (e.g., "After running `ansible-playbook...` at 14:32...")
