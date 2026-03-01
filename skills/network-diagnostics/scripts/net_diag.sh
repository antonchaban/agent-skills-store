#!/usr/bin/env bash
# net_diag.sh
# Runs a full non-destructive network diagnostic sweep from source to target
# Usage: ./net_diag.sh <target_host_or_ip> [port] [interface]

set -euo pipefail

TARGET="${1:-}"
PORT="${2:-}"
IFACE="${3:-$(ip route | awk '/default/ {print $5}' | head -1)}"

if [[ -z "$TARGET" ]]; then
  echo "Usage: $0 <target_host_or_ip> [port] [interface]" >&2
  exit 1
fi

echo "======================================"
echo " Network Diagnostic Report"
echo " Target: $TARGET | Port: ${PORT:-N/A} | Interface: $IFACE"
echo " Date: $(date -u)"
echo "======================================"

echo ""
echo "### L2 — Interface Status"
ip link show "$IFACE" 2>/dev/null || echo "[SKIP] Interface $IFACE not found"
ip -s link show "$IFACE" 2>/dev/null | grep -E "(RX|TX|errors|dropped)" || true

echo ""
echo "### L3 — DNS Resolution"
echo "Resolvers: $(cat /etc/resolv.conf | grep nameserver)"
if nslookup "$TARGET" >/dev/null 2>&1; then
  nslookup "$TARGET" 2>&1 | tail -6
  echo "[DNS] ✅ Resolved"
else
  echo "[DNS] ❌ Failed to resolve: $TARGET"
  echo "[DNS] Trying with dig..."
  dig "$TARGET" +short 2>&1 || echo "[DNS] dig also failed"
fi

echo ""
echo "### L3 — Routing"
TARGET_IP=$(getent hosts "$TARGET" | awk '{print $1}' || echo "$TARGET")
ip route get "$TARGET_IP" 2>/dev/null || echo "[ROUTE] Could not determine route to $TARGET_IP"
echo ""
echo "Traceroute (max 10 hops):"
traceroute -n -m 10 "$TARGET_IP" 2>/dev/null || echo "[TRACE] traceroute not available"

echo ""
echo "### L3/L4 — Local Firewall (read-only)"
if command -v firewall-cmd &>/dev/null; then
  firewall-cmd --list-all 2>/dev/null || echo "[FW] firewalld not active"
elif command -v ufw &>/dev/null; then
  ufw status verbose 2>/dev/null || echo "[FW] ufw not active"
elif command -v iptables &>/dev/null; then
  iptables -L INPUT -n --line-numbers 2>/dev/null | head -30 || echo "[FW] iptables not accessible"
else
  echo "[FW] No recognized firewall tool found"
fi

echo ""
echo "### L4 — Port Connectivity"
if [[ -n "$PORT" ]]; then
  if nc -zv -w 5 "$TARGET_IP" "$PORT" 2>&1; then
    echo "[PORT $PORT] ✅ Open"
  else
    echo "[PORT $PORT] ❌ Closed or filtered"
  fi

  echo "Local listener check (port $PORT):"
  ss -tlnp "sport = :$PORT" 2>/dev/null || echo "[SS] No local listener on $PORT"
else
  echo "[SKIP] No port specified — skipping L4 check"
fi

echo ""
echo "======================================"
echo " Diagnostic complete. Review findings above."
echo "======================================"
