#!/bin/bash
# Carrega site.env sem vazar segredo no log.
set -euo pipefail

OPBACKUP_ENV="${OPBACKUP_ENV:-/etc/opbackup/site.env}"

opb_log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $*"
  echo "$line"
  if [[ -n "${OPBACKUP_LOG:-}" ]]; then
    mkdir -p "$(dirname "$OPBACKUP_LOG")"
    echo "$line" >>"$OPBACKUP_LOG"
  fi
}

opb_load_env() {
  if [[ ! -f "$OPBACKUP_ENV" ]]; then
    echo "Falta $OPBACKUP_ENV" >&2
    exit 1
  fi
  set -a
  # shellcheck disable=SC1090
  . "$OPBACKUP_ENV"
  set +a
  : "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY vazio}"
  : "${RESTIC_PASSWORD:?RESTIC_PASSWORD vazio}"
  : "${AWS_ACCESS_KEY_ID:?AWS_ACCESS_KEY_ID vazio}"
  : "${AWS_SECRET_ACCESS_KEY:?AWS_SECRET_ACCESS_KEY vazio}"
  export RESTIC_REPOSITORY RESTIC_PASSWORD AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
  if [[ -n "${AWS_DEFAULT_REGION:-}" ]]; then
    export AWS_DEFAULT_REGION
  fi
}

opb_restic() {
  command -v restic >/dev/null || { echo "restic não está no PATH" >&2; exit 1; }
  restic "$@"
}

opb_host() {
  if [[ -n "${HOSTNAME_TAG:-}" ]]; then
    echo "$HOSTNAME_TAG"
  else
    hostname -s
  fi
}

opb_paths() {
  local p
  if [[ -n "${BACKUP_PATHS_FILE:-}" && -f "$BACKUP_PATHS_FILE" ]]; then
    while IFS= read -r p || [[ -n "$p" ]]; do
      p="${p%%#*}"
      p="$(echo "$p" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
      [[ -z "$p" ]] && continue
      printf '%s\n' "$p"
    done <"$BACKUP_PATHS_FILE"
    return
  fi
  : "${BACKUP_PATHS:?BACKUP_PATHS vazio}"
  # shellcheck disable=SC2086
  for p in $BACKUP_PATHS; do
    printf '%s\n' "$p"
  done
}
