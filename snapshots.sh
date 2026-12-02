#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/lib.sh"
opb_load_env
opb_restic snapshots -r "$RESTIC_REPOSITORY" --host "$(opb_host)" "$@"
