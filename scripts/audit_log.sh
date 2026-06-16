#!/usr/bin/env bash
# Append one JSON line per write action. Usage: audit_log.sh <action> <entity> <reason>
set -euo pipefail
action="${1:?action required}"; entity="${2:?entity required}"; reason="${3:-}"
log_path="${AUDIT_LOG_PATH:-$(dirname "$0")/../audit-log.jsonl}"
ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
printf '{"ts":"%s","action":"%s","entity":"%s","reason":"%s"}\n' \
  "$ts" "$(esc "$action")" "$(esc "$entity")" "$(esc "$reason")" >> "$log_path"
