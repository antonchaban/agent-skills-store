---
name: patch-compliance-auditor
description: >
  Use this skill when a DevOps engineer needs to audit installed package versions, check for
  outdated software, compare VM state against a known-good baseline, assess CVE exposure offline,
  or generate a compliance report for any host. Trigger when the user asks: "what packages are
  installed", "are we up to date", "check for vulnerabilities", "compliance check", "patch status",
  "security audit", "what version is running", "compare against baseline", "CVE check", or
  "generate an audit report". Designed for air-gapped environments — no internet access required.
  All commands are read-only. Outputs a structured audit report.
---

# Patch & Compliance Auditor Skill

Read-only, air-gap-safe package and compliance auditor. Compares installed software against
baselines, flags outdated versions, and generates structured audit reports — all without internet.

---

## Step 1: Identify Target and Scope

Before auditing, confirm:

1. **Target VM(s)** — from memory bank or ask user
2. **OS / distro** — detected automatically via `cat /etc/os-release`
3. **Audit scope** — choose one or more:
    - All installed packages
    - Specific package list (user-provided)
    - Running services only
    - Ansible-managed packages only (from playbook vars)
4. **Baseline source** — choose one:
    - Inline baseline (user pastes expected versions)
    - File on VM (`/etc/compliance/baseline.txt` or similar)
    - Ansible inventory vars (look for `required_packages` vars)
    - No baseline — just produce inventory for review

---

## Step 2: Detect OS and Package Manager

```bash
cat /etc/os-release
```

Then select commands based on result:

| OS Family | Package Manager | List Command |
|-----------|----------------|-------------|
| RHEL / CentOS / Rocky | rpm / dnf | `rpm -qa --queryformat '%{NAME} %{VERSION}-%{RELEASE}\n'` |
| Debian / Ubuntu | dpkg / apt | `dpkg-query -W -f='${Package} ${Version}\n'` |
| Alpine | apk | `apk list --installed` |
| Generic | pip (Python) | `pip list --format=columns` |
| Container image | varies | check `/etc/os-release` inside container |

---

## Step 3: Collect Installed Packages

```bash
# RHEL/Rocky — full installed package list
rpm -qa --queryformat '%{NAME} %{VERSION}-%{RELEASE} %{ARCH}\n' | sort

# Check specific package
rpm -q <package_name>

# Show package install date
rpm -qi <package_name> | grep -E "(Name|Version|Install Date)"

# Debian/Ubuntu
dpkg-query -W -f='${Package} ${Version} ${Architecture}\n' | sort

# Python packages (check virtualenvs too)
pip list --format=columns
find / -name "site-packages" -type d 2>/dev/null | head -10
```

---

## Step 4: Security & CVE Assessment (Offline)

In air-gapped environments, use local vulnerability data sources:

```bash
# Check if local CVE database exists
ls /var/lib/rpm/ | grep -i vuln
ls /etc/security/ 2>/dev/null
which oscap 2>/dev/null && echo "OpenSCAP available"

# OpenSCAP offline scan (if available)
oscap oval eval --report /tmp/vuln_report.html <local_oval_file.xml>

# Check for known weak configs
cat /etc/ssh/sshd_config | grep -iE "(PermitRootLogin|PasswordAuthentication|Protocol)"
cat /etc/sudoers | grep -v "^#" | grep -v "^$"

# Kernel version — cross-reference manually against CVE list
uname -r
```

### Offline CVE Reference

If an offline NVD / OVAL snapshot exists on the system, reference it:
```bash
find / -name "*.oval.xml" -o -name "nvd_*.json" 2>/dev/null | head -5
```

If no local CVE database exists, note it in the report and recommend providing one.
Use the script at `scripts/compare_baseline.sh` to diff installed vs expected.

---

## Step 5: Service Compliance Check

```bash
# List all running services
systemctl list-units --type=service --state=running --no-pager

# List enabled services (start at boot)
systemctl list-unit-files --type=service --state=enabled --no-pager

# Check for unexpected listeners
ss -tlnp
netstat -tlnp 2>/dev/null || ss -tlnp

# Check for SUID/SGID binaries (potential privilege escalation surface)
find /usr /bin /sbin -perm /4000 -type f 2>/dev/null
```

---

## Step 6: Generate Audit Report

Always produce a structured, timestamped report:

```
## Patch & Compliance Audit Report

Host: <hostname> (<IP>)
OS: <distro> <version>
Kernel: <uname -r>
Audit date: <timestamp>
Auditor: ssh-vm-controller session
Scope: <packages / services / all>

─────────────────────────────
### Package Baseline Comparison

| Package | Required | Installed | Status |
|---------|----------|-----------|--------|
| nginx   | ≥1.20    | 1.22.1    | ✅ OK  |
| openssl | ≥3.0     | 1.1.1k    | ❌ OUTDATED |
| python3 | 3.9      | 3.9.18    | ✅ OK  |

### Summary
- ✅ Compliant: N packages
- ❌ Outdated: N packages (details above)
- ⚠️ Missing: N packages
- 🔍 Unknown: N packages (not in baseline)

─────────────────────────────
### Service Compliance

Unexpected running services: <none / list>
Unexpected listeners: <none / list>
SUID binaries: <none / list>

─────────────────────────────
### CVE Exposure
<offline scan results OR "No local CVE database found — manual review required">

─────────────────────────────
### Recommendations (review before acting)
1. <package> should be updated from <old> to <new> — verify in internal repo first
2. <service> is running but not in approved list — review with team
3. <finding> — suggested remediation: <describe, do not execute>
```

---

## Hard Rules

- **Never install, update, or remove packages** — audit only
- **Never stop or disable services** — report findings only
- **Never run automated remediation** — produce recommendations, developer decides
- All findings go to the report — do not bury them in conversation
- If baseline file is missing → still produce a full inventory, flag "no baseline to compare against"
- Pass log analysis of audit tool output to **log-analyzer skill** if verbose output is large

---

## Session Startup — Read Memory Bank First

Before auditing, read:

1. `.cline/memory-bank.md` — when last audit ran, its outcome, baseline file location
2. `.cline/activecontext.md` — which VM or compliance scope is being checked now
3. `.cline/progress.md` — if this is a multi-VM audit, which hosts are already done

Extract:
- Target VM(s) for this audit
- Baseline file path (often noted in memory bank after first setup)
- Previous audit date and findings (to compare delta)
- Any packages flagged in prior sessions

## Memory Bank Writes

After each audit, append to `memory-bank.md`:
```
## <date> — Audit: <hostname>
- OS: <distro + version>
- Baseline: <path used>
- Result: ✅ <N> compliant / ❌ <N> outdated / ❌ <N> missing
- Notable findings: <key issues>
- Full report: .cline/ssh-sessions/<session-file>.md
```