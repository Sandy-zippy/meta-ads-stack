#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
LOG="$(mktemp)"
AUDIT_LOG_PATH="$LOG" ./audit_log.sh "pause" "act_123/adset_456" "CPL 42% over target"
line="$(tail -n1 "$LOG")"
echo "$line" | grep -q '"action":"pause"'        || { echo "FAIL action"; exit 1; }
echo "$line" | grep -q '"entity":"act_123/adset_456"' || { echo "FAIL entity"; exit 1; }
echo "$line" | grep -q '"reason":"CPL 42% over target"'  || { echo "FAIL reason"; exit 1; }
echo "$line" | grep -q '"ts":'                    || { echo "FAIL ts"; exit 1; }
echo "PASS"
