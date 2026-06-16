#!/usr/bin/env bash
# Headless watchdog: run the ad-watchdog skill via Claude Code, email the report
# + approve-to-act CTA. Report + propose only; execution is the separate,
# human-approved ad-optimizer run. Set DRY_RUN=1 to print instead of email.
set -euo pipefail
cd "$(dirname "$0")/.."

PROMPT="Run the ad-watchdog skill against config/accounts.yaml for the last 7 days. Output the report and the ranked actions list."
REPORT="$(claude -p "$PROMPT")"
echo "$REPORT"

EMAIL="$(grep -A2 'reporting:' config/accounts.yaml | grep 'email' | sed 's/.*email: *//; s/"//g' | tr -d ' ' || true)"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "DRY_RUN: would email report to ${EMAIL:-unset} with approve-to-act CTA"
  exit 0
fi

printf '%s\n\nReply APPROVE <entity> to execute via the ad-optimizer skill.\n' "$REPORT" \
  | mail -s "Meta Ads Stack — weekly watchdog" "$EMAIL"
