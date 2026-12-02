#!/bin/bash
# OpBackup Linux — restic CLI (CentOS 7+)
set -euo pipefail

ENV_SRC=""
PREFIX=/opt/opbackup-linux
ETC=/etc/opbackup

usage() {
  echo "Uso: $0 --env /root/site.env"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_SRC="${2:-}"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "Opção desconhecida: $1" >&2; usage ;;
  esac
done

[[ -n "$ENV_SRC" && -f "$ENV_SRC" ]] || usage
[[ "$(id -u)" -eq 0 ]] || { echo "rode como root" >&2; exit 1; }

prompt_if_empty() {
  local var="$1" label="$2"
  eval "local cur=\${$var:-}"
  if [[ -n "$cur" ]]; then
    return
  fi
  if [[ -t 0 ]]; then
    printf "%s: " "$label" >&2
    stty -echo
    read -r cur
    stty echo
    echo >&2
    eval "$var=\$cur"
  else
    echo "$var vazio em $ENV_SRC (preencha ou rode no TTY)" >&2
    exit 1
  fi
}

set -a
# shellcheck disable=SC1090
. "$ENV_SRC"
set +a

prompt_if_empty AWS_ACCESS_KEY_ID "AWS_ACCESS_KEY_ID"
prompt_if_empty AWS_SECRET_ACCESS_KEY "AWS_SECRET_ACCESS_KEY"
prompt_if_empty RESTIC_PASSWORD "RESTIC_PASSWORD"
: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY vazio}"
: "${BACKUP_PATHS:?BACKUP_PATHS vazio — ou defina BACKUP_PATHS_FILE}"
RESTIC_VERSION="${RESTIC_VERSION:-0.17.3}"
ONCALENDAR="${ONCALENDAR:-*-*-* 02:30:00}"

HERE="$(cd "$(dirname "$0")" && pwd)"

install_pkg() {
  if command -v yum >/dev/null 2>&1; then
    yum -y install "$@" >/dev/null
  elif command -v dnf >/dev/null 2>&1; then
    dnf -y install "$@" >/dev/null
  elif command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" >/dev/null
  fi
}

command -v curl >/dev/null || install_pkg curl
command -v bunzip2 >/dev/null || install_pkg bzip2

echo "Instalando restic ${RESTIC_VERSION} (oficial, estático)..."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
url="https://github.com/restic/restic/releases/download/v${RESTIC_VERSION}/restic_${RESTIC_VERSION}_linux_amd64.bz2"
curl -fsSL -o "$tmp/restic.bz2" "$url"
bunzip2 -c "$tmp/restic.bz2" > /usr/local/bin/restic
chmod 0755 /usr/local/bin/restic
/usr/local/bin/restic version

install -d -m 0755 "$PREFIX" "$ETC" /var/log/opbackup
install -m 0755 "$HERE/lib.sh" "$HERE/backup.sh" "$HERE/restore.sh" \
  "$HERE/snapshots.sh" "$HERE/forget.sh" "$HERE/opbackup-linux" "$PREFIX/"
install -m 0755 "$HERE/opbackup-linux" /usr/local/bin/opbackup-linux

umask 077
{
  grep -v -E '^(AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY|RESTIC_PASSWORD)=' "$ENV_SRC" || true
  echo "AWS_ACCESS_KEY_ID=${AWS_ACCESS_KEY_ID}"
  echo "AWS_SECRET_ACCESS_KEY=${AWS_SECRET_ACCESS_KEY}"
  echo "RESTIC_PASSWORD=${RESTIC_PASSWORD}"
} >"$ETC/site.env"
chmod 0600 "$ETC/site.env"

export OPBACKUP_ENV="$ETC/site.env"
# shellcheck disable=SC1090
. "$PREFIX/lib.sh"
opb_load_env

echo "Inicializando repositório restic (ok se já existir)..."
set +e
init_out="$(opb_restic init -r "$RESTIC_REPOSITORY" 2>&1)"
init_rc=$?
set -e
if [[ $init_rc -ne 0 ]] && ! echo "$init_out" | grep -qi 'already initialized\|already exists'; then
  echo "$init_out" >&2
  exit $init_rc
fi
echo "Repositório pronto."

if command -v systemctl >/dev/null 2>&1 && [[ -d /etc/systemd/system ]]; then
  cat > /etc/systemd/system/opbackup-restic.service <<EOF
[Unit]
Description=OpBackup Linux (restic)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Environment=OPBACKUP_ENV=$ETC/site.env
Environment=OPBACKUP_LOG=/var/log/opbackup/restic.log
ExecStart=$PREFIX/backup.sh
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7
EOF
  cat > /etc/systemd/system/opbackup-restic.timer <<EOF
[Unit]
Description=OpBackup Linux diário

[Timer]
OnCalendar=$ONCALENDAR
Persistent=true
RandomizedDelaySec=900

[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
  systemctl enable --now opbackup-restic.timer
  echo "Timer systemd ligado ($ONCALENDAR)."
else
  cronf=/etc/cron.d/opbackup-restic
  echo "30 2 * * * root OPBACKUP_ENV=$ETC/site.env OPBACKUP_LOG=/var/log/opbackup/restic.log $PREFIX/backup.sh" >"$cronf"
  chmod 0644 "$cronf"
  echo "Cron em $cronf (02:30)."
fi

echo
echo "OpBackup Linux instalado."
echo "  backup agora:  opbackup-linux backup"
echo "  snapshots:     opbackup-linux snapshots"
echo "  restore:       opbackup-linux restore latest /mnt/restore"
