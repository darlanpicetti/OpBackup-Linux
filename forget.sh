#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/lib.sh"
opb_load_env

KEEP_DAILY="${KEEP_DAILY:-0}"
KEEP_WEEKLY="${KEEP_WEEKLY:-0}"
KEEP_MONTHLY="${KEEP_MONTHLY:-0}"
if [[ "$KEEP_DAILY" -eq 0 && "$KEEP_WEEKLY" -eq 0 && "$KEEP_MONTHLY" -eq 0 ]]; then
  echo "KEEP_* todos 0 — nada a esquecer."
  exit 0
fi
args=(forget -r "$RESTIC_REPOSITORY" --host "$(opb_host)" --prune --tag opbackup-linux)
[[ "$KEEP_DAILY" -gt 0 ]] && args+=(--keep-daily "$KEEP_DAILY")
[[ "$KEEP_WEEKLY" -gt 0 ]] && args+=(--keep-weekly "$KEEP_WEEKLY")
[[ "$KEEP_MONTHLY" -gt 0 ]] && args+=(--keep-monthly "$KEEP_MONTHLY")
opb_restic "${args[@]}"
