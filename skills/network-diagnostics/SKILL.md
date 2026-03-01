---
name: network-diagnostics
description: >
  Use this skill when diagnosing any network-related issue on remote VMs or infrastructure,
  especially in air-gapped environments. Trigger when the user mentions: "can't connect",
  "connection refused", "timeout", "DNS not resolving", "unreachable host", "firewall issue",
  "port not open", "routing problem", "network trace", "ping failing", "SSH not working",
  "service not reachable", or any symptom suggesting a network fault. Also trigger when
  Ansible reports "UNREACHABLE" hosts or SSH connections fail in the ssh-vm-controller skill.
  All diagnostics are non-destructive read-only commands only. Uses systematic OSI-layer
  approach: DNS → routing → firewall → port → application.
---

# Network Diagnostics Skill

Systematic, non-destructive network fault diagnosis for air-gapped infrastructure.
Works layer by layer from DNS to application. No changes, no destructive commands.

---

## Diagnostic Philosophy

Always work **bottom-up through layers** — don't jump to conclusions.
A "connection refused" could be DNS, routing, firewall, or app — check in order.

```
Layer 7 — Application  →  Is the service running? What does it log?
Layer 4 — Transport    →  Is the port open and accepting?
Layer 3 — Network      →  Can packets route there? Any firewall dropping?
Layer 3 — DNS          →  Does the hostname resolve correctly?
Layer 1/2 — Physical   →  Is the interface up? Any errors?
```

---

## Step 1: Gather Symptoms

Before running any commands, collect from the user or memory bank:

- **Source host** (where the connection originates)
- **Target host** (hostname or IP)
- **Target port / service** (e.g., 443, 8080, SSH, PostgreSQL)
- **Error message** (exact text if available)
- **When it started** (always worked / just broke / never worked)
- **What changed** (deployment? config? firewall rule?)

Map to OSI layer and start there, but still verify layers below it.

---

## Step 2: Layer-by-Layer Commands

### 🔌 Layer 1–2: Interface & Physical

```bash
ip link show                          # Interface state (UP/DOWN)
ip -s link show <interface>           # Packet errors, drops
ethtool <interface>                   # Link speed, duplex (if available)
cat /proc/net/dev                     # RX/TX errors per interface
```

### 🌐 Layer 3: DNS Resolution

```bash
# In air-gapped env — no external DNS, use internal resolvers only
cat /etc/resolv.conf                  # Which DNS servers are configured?
nslookup <hostname>                   # Basic resolution
dig <hostname>                        # Detailed DNS response
dig @<internal_dns_ip> <hostname>     # Test specific resolver
host <hostname>                       # Reverse lookup check
```

**Common air-gap DNS issues:**
- `/etc/resolv.conf` pointing to external DNS (8.8.8.8) — will silently fail
- FQDN vs short hostname — always test both
- Split-horizon DNS misconfiguration

### 🗺️ Layer 3: Routing

```bash
ip route show                         # Routing table
ip route get <target_ip>              # Which route will be used?
traceroute -n <target_ip>             # Hop-by-hop path (use -n to skip DNS)
traceroute -T -p <port> <target_ip>   # TCP traceroute to specific port
```

### 🔥 Layer 3–4: Firewall (local)

```bash
# Check local firewall rules (non-destructive read only)
iptables -L -n -v                     # All chains with packet counts
iptables -L INPUT -n -v               # Inbound rules
iptables -L OUTPUT -n -v              # Outbound rules
firewall-cmd --list-all               # firewalld (RHEL/CentOS)
ufw status verbose                    # ufw (Ubuntu/Debian)
nft list ruleset                      # nftables
```

### 📡 Layer 4: Port Connectivity

```bash
# From source to target
nc -zv <target_ip> <port>             # TCP port check
nc -zvu <target_ip> <port>            # UDP port check
ss -tlnp | grep <port>                # Is port listening locally?
ss -tlnp sport = :<port>              # Specific port listener
curl -v telnet://<target_ip>:<port>   # Verbose TCP connect test
```

### 🖥️ Layer 7: Application

```bash
systemctl status <service>            # Is the service running?
journalctl -u <service> -n 50 --no-pager  # Recent service logs
curl -v http://<target>:<port>/health # HTTP health check (GET only)
curl -vk https://<target>:<port>/     # HTTPS (k = skip cert verify for diagnosis)
```

---

## Step 3: Diagnosis Report Format

After gathering data, always produce a structured report:

```
## Network Diagnosis Report

Source: <hostname>
Target: <hostname / IP>
Service: <port / protocol>
Symptom: <what the user reported>

### Layer Check Results

| Layer | Component | Status | Finding |
|-------|-----------|--------|---------|
| L2    | Interface eth0 | ✅ UP | No errors |
| L3    | DNS resolution | ❌ FAIL | hostname not resolving |
| L3    | Routing | ⚠️ WARN | Route exists but via unexpected gateway |
| L4    | Port 8080 | ✅ OPEN | nc -zv succeeded |
| L7    | Application | ✅ OK | Service running, no errors in logs |

### Root Cause
<single sentence — be specific, never vague>

### Recommended Fix
<concrete command or config change — describe but do NOT execute without approval>

### Verification Command (after fix)
<command to confirm the fix worked>
```

---

## Common Air-Gap Failure Patterns

| Symptom | Likely Cause | Check |
|---------|-------------|-------|
| `UNREACHABLE` in Ansible | SSH port blocked or wrong IP | `nc -zv <host> 22` |
| DNS fails for internal hosts | Wrong resolver in `/etc/resolv.conf` | `cat /etc/resolv.conf` |
| HTTPS cert errors | Internal CA not trusted | `curl -v https://...` cert chain |
| Intermittent timeouts | MTU mismatch (common in tunnels) | `ping -M do -s 1400 <host>` |
| Service reachable by IP not hostname | Split-horizon DNS miss | `dig <hostname>` vs `dig @<internal_dns>` |
| New VM unreachable | Static route missing | `ip route get <new_vm_ip>` |

---

## Hard Rules

- **Never modify** firewall rules, routing tables, or DNS config — diagnose only
- **Never run** `iptables -F`, `ufw disable`, or any flush/disable command
- If fix requires changes → describe the change, show the exact command, ask for approval
- Pass any service log analysis to the **log-analyzer skill**

---

## Session Startup — Read Memory Bank First

Before running any diagnostic commands, read:

1. `.cline/memory-bank.md` — known topology, previously resolved issues, VM IPs
2. `.cline/activecontext.md` — what connectivity problem is being investigated
3. Latest `.cline/ssh-sessions/session_*.md` — what was already checked this session

Extract:
- Source and target hosts (may already be known from previous sessions)
- Previously confirmed working layers (skip re-checking them)
- Prior resolution attempts and outcomes
- Any known network quirks noted in memory bank (MTU issues, split DNS, etc.)

## Memory Bank Writes

After diagnosis, append to `memory-bank.md`:
```
## <date> — Network: <symptom> on <host>
- Source: <host>, Target: <host>:<port>
- Root cause: <finding>
- Resolution: <fix applied or recommended>
- Layers confirmed working: L2 ✅ / L3-DNS ✅ / L3-routing ❌ / L4 ❓
```