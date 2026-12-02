#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/lib.sh"
OPBACKUP_LOG="${OPBACKUP_LOG:-/var/log/opbackup/restic.log}"
opb_load_env

mapfile -t PATHS < <(opb_paths)
if [[ ${#PATHS[@]} -eq 0 ]]; then
  opb_log "nenhum caminho em BACKUP_PATHS"
  exit 1
fi
for p in "${PATHS[@]}"; do
  if [[ ! -e "$p" ]]; then
    opb_log "caminho inexistente: $p"
    exit 1
  fi
done

host="$(opb_host)"
args=(backup -r "$RESTIC_REPOSITORY" --host "$host" --tag opbackup-linux)
if [[ -n "${CLIENTE:-}" ]]; then
  args+=(--tag "cliente=${CLIENTE}")
fi
if [[ -n "${EXCLUDES:-}" ]]; then
  # shellcheck disable=SC2086
  for e in $EXCLUDES; do
    args+=(--exclude "$e")
  done
fi
args+=("${PATHS[@]}")

opb_log "backup host=$host paths=${PATHS[*]}"
# unlock de lock órfão deste host (não --remove-all)
opb_restic unlock -r "$RESTIC_REPOSITORY" >/dev/null 2>&1 || true
opb_restic "${args[@]}"
opb_log "backup ok"
