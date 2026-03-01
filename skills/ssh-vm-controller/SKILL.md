---
name: ssh-vm-controller
description: >
  Use this skill whenever the user needs to connect to a remote VM via SSH (including through a jump server/bastion host),
  run commands on VMs, execute Ansible playbooks, inspect infrastructure, or interact with any remote Linux host.
  Trigger this skill when the user mentions: SSH, jump server, bastion, VM connection, Ansible controller, remote execution,
  infrastructure commands, or asks to "connect to", "run on", "check status of" any server or host.
  Also trigger when the user wants to view host inventory, select a target VM, or run non-destructive operational tasks remotely.
  This skill enforces a strict non-destructive command policy and maintains a memory bank of all executed commands.
---

# SSH VM Controller Skill

A safe, audited SSH session manager for connecting to VMs via a jump server, resolving hosts from a GitLab Ansible inventory, and executing **non-destructive commands only**.

---

## Step 1: Gather Connection Prerequisites

Before attempting any SSH connection, collect the following (ask the user if not already provided):

1. **Jump server address** (hostname or IP of the bastion/jump host)
2. **SSH username** (default: `ansible` or `ubuntu` — ask if unsure)
3. **Authentication method**: SSH key (preferred) or password
   - If password auth: ask for password securely, warn that it will be used only for this session
4. **GitLab repository URL** containing the Ansible inventory

Never assume or hallucinate any of these values.

---

## Step 2: Fetch Ansible Inventory from GitLab

Once the GitLab repo URL is known, fetch the inventory to resolve available hosts.

Use the script at `scripts/fetch_inventory.sh` to clone or pull the repo and parse host definitions.

```bash
# The script will output a list of hosts and groups, e.g.:
# [controllers]
# controller-vm-01 ansible_host=10.0.1.10
# [app_servers]
# app-vm-01 ansible_host=10.0.1.20
# app-vm-02 ansible_host=10.0.1.21
```

Parse `inventory/hosts` or `inventory/hosts.yml` depending on format (INI or YAML).

### Host Selection Rules

- **For Ansible playbook execution**: default to the `[controllers]` group host — this is where Ansible is installed.
- **For application checks or log inspection**: select from the appropriate group.
- **Only auto-select a VM if you are 100% certain** based on inventory context and user's stated task.
- **Otherwise: present the list and ask the user which VM to use.** Do not guess.

---

## Step 3: Establish SSH Connection

Use ProxyJump syntax:

```bash
ssh -J <jump_user>@<jumpserver> <user>@<target_host>
# With password (sshpass):
sshpass -p '<password>' ssh -o StrictHostKeyChecking=no -J <jump_user>@<jumpserver> <user>@<target_host>
```

For key-based auth, ensure the key is available or ask the user for the path:
```bash
ssh -i ~/.ssh/id_rsa -J <user>@<jumpserver> <user>@<target_host>
```

Always verify the connection succeeded before proceeding.

---

## Step 4: Non-Destructive Command Policy

### ✅ ALLOWED commands (read-only, status, inspection)

```
ls, cat, less, head, tail, grep, awk, sed (read-only), find, df, du, free, top, htop,
ps, netstat, ss, ip, ping, curl (GET only), wget --spider, systemctl status,
journalctl, hostname, whoami, uptime, uname, env, printenv, echo, pwd,
ansible --version, ansible-playbook --check (dry-run), ansible-inventory --list,
git status, git log, git diff (read-only)
```

### ❌ FORBIDDEN commands — never execute

```
rm, rmdir, dd, mkfs, fdisk, parted, shred,
systemctl stop/disable/mask, kill, killall, pkill,
iptables -F / -D, ufw disable,
passwd, userdel, groupdel,
DROP/DELETE/TRUNCATE (SQL),
ansible-playbook (without --check, unless explicitly approved by user),
> (overwrite redirect), | rm, xargs rm
```

If the user asks to run a forbidden command, **refuse and explain** why it's restricted. Suggest a safe alternative if one exists.

---

## Step 5: Command Memory Bank

Maintain a **running log** of all commands executed in the current context window. Update this after every command.

### Memory Bank Format

```
## SSH Session Memory Bank
- Session start: <timestamp>
- Jump server: <host>
- Target VM: <hostname> (<IP>)
- User: <username>

### Commands Executed
1. [HH:MM] `<command>` → <brief result summary>
2. [HH:MM] `<command>` → <brief result summary>
...
```

Display the memory bank when:
- User asks "what have we run so far?"
- Before suggesting follow-up commands
- At session end/summary

---

## Step 6: Ansible Playbook Execution

When running Ansible playbooks on the controller VM:

1. Confirm the playbook path exists (`ls` the playbooks directory)
2. Always run `--check` (dry-run) first unless user explicitly says "run for real"
3. Show the user the dry-run output and ask for confirmation before actual execution
4. After execution, capture and summarize the output (pass to **log-analyzer skill** if errors are present)

```bash
# Dry run
ansible-playbook -i inventory/hosts playbooks/<name>.yml --check

# Real run (only after explicit user confirmation)
ansible-playbook -i inventory/hosts playbooks/<name>.yml
```

---

## Error Handling

- If SSH connection fails: report the exact error, suggest checking jump server availability, credentials, and firewall rules
- If inventory not found: report which paths were checked, ask user to confirm repo structure
- If command output is very long: summarize and offer to pipe through **log-analyzer skill** for filtered output
- Never retry a failed command more than once without confirming with the user

---

## Security Notes

- Never log or display passwords in plain text in responses
- Warn user if password auth is used (recommend key-based auth)
- Do not persist credentials between sessions
- If `StrictHostKeyChecking` is disabled, warn the user
