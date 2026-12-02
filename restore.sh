#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/lib.sh"
opb_load_env

SNAP="${1:-}"
TARGET="${2:-}"
if [[ -z "$SNAP" || -z "$TARGET" ]]; then
  echo "Uso: $0 <snapshot|latest> /caminho/destino [include...]" >&2
  exit 1
fi
shift 2
mkdir -p "$TARGET"
args=(restore "$SNAP" -r "$RESTIC_REPOSITORY" --target "$TARGET" --host "$(opb_host)")
for inc in "$@"; do
  args+=(--include "$inc")
done
opb_restic "${args[@]}"
echo "Restaurado em $TARGET"
