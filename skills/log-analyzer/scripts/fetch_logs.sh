#!/usr/bin/env bash
# fetch_logs.sh
# Token-efficient log fetching with progressive escalation
# Usage: ./fetch_logs.sh <log_source> [level] [since_time] [until_time]
#
# log_source: file path OR service name (for journald use "service:<name>")
# level: 1 (default), 2, 3, 4
# since_time: ISO timestamp for level 3 (e.g. "2024-01-15 14:00:00")
# until_time: ISO timestamp for level 3

set -euo pipefail

SOURCE="${1:-}"
LEVEL="${2:-1}"
SINCE="${3:-}"
UNTIL="${4:-}"

ERROR_PATTERN="(error|fail|fatal|critical|exception|traceback|denied|refused|timeout|FAILED|ERROR|FATAL)"

if [[ -z "$SOURCE" ]]; then
  echo "Usage: $0 <log_source> [level 1-4] [since_time] [until_time]" >&2
  exit 1
fi

echo "[fetch_logs] Source: $SOURCE | Level: $LEVEL"
echo "---"

# Detect if source is a journald service
if [[ "$SOURCE" == service:* ]]; then
  SERVICE="${SOURCE#service:}"
  case "$LEVEL" in
    1)
      journalctl -u "$SERVICE" -n 100 --no-pager | grep -iE "$ERROR_PATTERN" || echo "[no errors found in last 100 lines]"
      ;;
    2)
      journalctl -u "$SERVICE" -n 300 --no-pager | grep -iE "$ERROR_PATTERN" | tail -n 50 || echo "[no errors found in last 300 lines]"
      ;;
    3)
      if [[ -z "$SINCE" || -z "$UNTIL" ]]; then
        echo "[ERROR] Level 3 requires since_time and until_time" >&2
        exit 1
      fi
      journalctl -u "$SERVICE" --since "$SINCE" --until "$UNTIL" --no-pager | grep -iE "$ERROR_PATTERN" || echo "[no errors in time window]"
      ;;
    4)
      journalctl -u "$SERVICE" -n 500 --no-pager
      ;;
  esac
else
  # File-based log
  if [[ ! -f "$SOURCE" ]]; then
    echo "[ERROR] Log file not found: $SOURCE" >&2
    exit 1
  fi

  TOTAL_LINES=$(wc -l < "$SOURCE")
  echo "[info] Total lines in file: $TOTAL_LINES"

  case "$LEVEL" in
    1)
      tail -n 100 "$SOURCE" | grep -iE "$ERROR_PATTERN" || echo "[no errors found in last 100 lines]"
      ;;
    2)
      tail -n 300 "$SOURCE" | grep -C 3 -iE "$ERROR_PATTERN" | tail -n 80 || echo "[no errors found in last 300 lines]"
      ;;
    3)
      if [[ -z "$SINCE" ]]; then
        echo "[ERROR] Level 3 requires a timestamp pattern (since_time)" >&2
        exit 1
      fi
      awk "/$SINCE/" "$SOURCE" | grep -iE "$ERROR_PATTERN" || echo "[no errors in time window]"
      ;;
    4)
      tail -n 500 "$SOURCE"
      ;;
  esac
fi

echo "---"
echo "[fetch_logs] Done."
