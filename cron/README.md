# Weekly watchdog (cron)

Runs the `ad-watchdog` skill on a schedule and emails you a report with ranked,
**approve-to-act** proposals. It never writes to your account. Execution is the
separate, human-approved `ad-optimizer` run.

## Test it first

```bash
DRY_RUN=1 ./weekly-watchdog.sh
```

Prints the report and the email it *would* send, without sending.

## macOS (launchd) — weekly, Monday 09:00

1. Edit `com.metaads.watchdog.plist` and replace every `REPLACE_WITH_ABS_PATH`
   with the absolute path to this repo.
2. Install:

```bash
cp com.metaads.watchdog.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.metaads.watchdog.plist
```

## Linux (cron) — weekly, Monday 09:00

```cron
0 9 * * 1  /bin/bash /ABS/PATH/meta-ads-stack/cron/weekly-watchdog.sh
```

The report email address comes from `reporting.email` in `config/accounts.yaml`.
