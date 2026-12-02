#!/bin/bash
# OpBackup Linux — um arquivo. Público. Sem agente Windows.
set -euo pipefail
export PATH="/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

OPBACKUP_ENV="${OPBACKUP_ENV:-/etc/opbackup/site.env}"
OPBACKUP_LOG="${OPBACKUP_LOG:-/var/log/opbackup/restic.log}"
RESTIC_VERSION="${RESTIC_VERSION:-0.17.3}"
RESTIC_BIN="${RESTIC_BIN:-/usr/local/bin/restic}"
SELF="$(readlink -f "$0" 2>/dev/null || python -c "import os,sys; print(os.path.realpath(sys.argv[1]))" "$0")"

usage() {
  cat <<'EOF'
Uso:
  sudo ./opbackup.sh setup              pergunta o destino e instala
  sudo ./opbackup.sh setup --env FILE   usa um site.env pronto
  sudo ./opbackup.sh backup
  sudo ./opbackup.sh snapshots
  sudo ./opbackup.sh restore latest /mnt/restore
  sudo ./opbackup.sh forget
EOF
  exit 1
}

need_root() {
  [[ "$(id -u)" -eq 0 ]] || { echo "rode como root (sudo)" >&2; exit 1; }
}

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $*"
  echo "$line"
  mkdir -p "$(dirname "$OPBACKUP_LOG")" 2>/dev/null || true
  echo "$line" >>"$OPBACKUP_LOG" 2>/dev/null || true
}

ask() {
  local var="$1" label="$2" def="${3:-}" silent="${4:-}"
  eval "local cur=\${$var:-}"
  if [[ -n "$cur" ]]; then
    return
  fi
  if [[ -n "$def" ]]; then
    printf "%s [%s]: " "$label" "$def" >&2
  else
    printf "%s: " "$label" >&2
  fi
  if [[ "$silent" == 1 ]]; then
    stty -echo
    read -r cur
    stty echo
    echo >&2
  else
    read -r cur
  fi
  [[ -z "$cur" ]] && cur="$def"
  eval "$var=\$cur"
}

load_env() {
  if [[ ! -f "$OPBACKUP_ENV" ]]; then
    echo "Falta $OPBACKUP_ENV — rode: sudo $0 setup" >&2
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
  [[ -n "${AWS_DEFAULT_REGION:-}" ]] && export AWS_DEFAULT_REGION
}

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

ensure_restic() {
  if [[ -x "$RESTIC_BIN" ]]; then
    return
  fi
  command -v curl >/dev/null || install_pkg curl
  command -v bunzip2 >/dev/null || install_pkg bzip2
  echo "baixando restic ${RESTIC_VERSION}..."
  local tmp
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/restic.bz2" \
    "https://github.com/restic/restic/releases/download/v${RESTIC_VERSION}/restic_${RESTIC_VERSION}_linux_amd64.bz2"
  bunzip2 -c "$tmp/restic.bz2" > "$RESTIC_BIN"
  chmod 0755 "$RESTIC_BIN"
  rm -rf "$tmp"
  "$RESTIC_BIN" version
}

host_tag() {
  if [[ -n "${HOSTNAME_TAG:-}" ]]; then
    echo "$HOSTNAME_TAG"
  else
    hostname -s
  fi
}

path_list() {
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

cmd_setup() {
  need_root
  local env_src=""
  if [[ "${1:-}" == --env ]]; then
    env_src="${2:-}"
    [[ -n "$env_src" && -f "$env_src" ]] || { echo "arquivo --env não encontrado" >&2; exit 1; }
  fi

  if [[ -n "$env_src" ]]; then
    set -a
    # shellcheck disable=SC1090
    . "$env_src"
    set +a
  elif [[ -t 0 ]]; then
    echo "Destino S3 do painel OpBackup (um prefixo por cliente)."
    ask RESTIC_REPOSITORY "Repositório restic (s3:endpoint/bucket/prefixo)"
    ask AWS_DEFAULT_REGION "Região AWS/Wasabi" "us-east-1"
    ask AWS_ACCESS_KEY_ID "Access key"
    ask AWS_SECRET_ACCESS_KEY "Secret key" "" 1
    ask RESTIC_PASSWORD "Senha restic do destino" "" 1
    ask BACKUP_PATHS "Pastas (espaço)" "/dados"
    ask CLIENTE "Nome do cliente (tag)" ""
  else
    echo "sem TTY: use sudo $0 setup --env /root/site.env" >&2
    exit 1
  fi

  : "${RESTIC_REPOSITORY:?}"
  : "${AWS_ACCESS_KEY_ID:?}"
  : "${AWS_SECRET_ACCESS_KEY:?}"
  : "${RESTIC_PASSWORD:?}"
  : "${BACKUP_PATHS:?}"
  AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

  ensure_restic
  install -d -m 0755 /opt/opbackup-linux /etc/opbackup /var/log/opbackup
  install -m 0755 "$SELF" /opt/opbackup-linux/opbackup.sh
  ln -sfn /opt/opbackup-linux/opbackup.sh /usr/local/bin/opbackup
  ln -sfn /opt/opbackup-linux/opbackup.sh /usr/bin/opbackup

  umask 077
  cat >"$OPBACKUP_ENV" <<EOF
CLIENTE=${CLIENTE:-}
HOSTNAME_TAG=${HOSTNAME_TAG:-}
RESTIC_REPOSITORY=${RESTIC_REPOSITORY}
AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION}
AWS_ACCESS_KEY_ID=${AWS_ACCESS_KEY_ID}
AWS_SECRET_ACCESS_KEY=${AWS_SECRET_ACCESS_KEY}
RESTIC_PASSWORD=${RESTIC_PASSWORD}
BACKUP_PATHS=${BACKUP_PATHS}
EXCLUDES=${EXCLUDES:-}
KEEP_DAILY=${KEEP_DAILY:-7}
KEEP_WEEKLY=${KEEP_WEEKLY:-4}
KEEP_MONTHLY=${KEEP_MONTHLY:-6}
EOF
  chmod 0600 "$OPBACKUP_ENV"

  load_env
  echo "inicializando repositório (ok se já existir)..."
  set +e
  init_out="$("$RESTIC_BIN" init -r "$RESTIC_REPOSITORY" 2>&1)"
  init_rc=$?
  set -e
  if [[ $init_rc -ne 0 ]] && ! echo "$init_out" | grep -qi 'already initialized\|already exists'; then
    echo "$init_out" >&2
    exit "$init_rc"
  fi

  local oncal="${ONCALENDAR:-*-*-* 02:30:00}"
  if command -v systemctl >/dev/null 2>&1 && [[ -d /etc/systemd/system ]]; then
    cat > /etc/systemd/system/opbackup.service <<EOF
[Unit]
Description=OpBackup Linux
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
Environment=OPBACKUP_ENV=$OPBACKUP_ENV
ExecStart=/opt/opbackup-linux/opbackup.sh backup
Nice=10
EOF
    cat > /etc/systemd/system/opbackup.timer <<EOF
[Unit]
Description=OpBackup Linux diário
[Timer]
OnCalendar=$oncal
Persistent=true
RandomizedDelaySec=900
[Install]
WantedBy=timers.target
EOF
    systemctl daemon-reload
    systemctl enable --now opbackup.timer
    echo "agendado: $oncal"
  else
    echo "30 2 * * * root OPBACKUP_ENV=$OPBACKUP_ENV /opt/opbackup-linux/opbackup.sh backup" > /etc/cron.d/opbackup
    chmod 0644 /etc/cron.d/opbackup
    echo "cron 02:30 gravado"
  fi

  echo
  echo "pronto. backup agora:  sudo opbackup backup"
}

cmd_backup() {
  need_root
  load_env
  ensure_restic
  local p host
  host="$(host_tag)"
  local -a paths=()
  while IFS= read -r p; do
    paths+=("$p")
  done < <(path_list)
  [[ ${#paths[@]} -gt 0 ]] || { log "nenhum caminho"; exit 1; }
  for p in "${paths[@]}"; do
    [[ -e "$p" ]] || { log "caminho inexistente: $p"; exit 1; }
  done
  local -a args=(backup -r "$RESTIC_REPOSITORY" --host "$host" --tag opbackup-linux)
  [[ -n "${CLIENTE:-}" ]] && args+=(--tag "cliente=${CLIENTE}")
  if [[ -n "${EXCLUDES:-}" ]]; then
    # shellcheck disable=SC2086
    for e in $EXCLUDES; do
      args+=(--exclude "$e")
    done
  fi
  args+=("${paths[@]}")
  log "backup host=$host paths=${paths[*]}"
  "$RESTIC_BIN" unlock -r "$RESTIC_REPOSITORY" >/dev/null 2>&1 || true
  "$RESTIC_BIN" "${args[@]}"
  log "backup ok"
}

cmd_snapshots() {
  load_env
  ensure_restic
  "$RESTIC_BIN" snapshots -r "$RESTIC_REPOSITORY" --host "$(host_tag)" "$@"
}

cmd_restore() {
  need_root
  load_env
  ensure_restic
  local snap="${1:-}" target="${2:-}"
  [[ -n "$snap" && -n "$target" ]] || { echo "uso: $0 restore latest /mnt/restore" >&2; exit 1; }
  shift 2
  mkdir -p "$target"
  local -a args=(restore "$snap" -r "$RESTIC_REPOSITORY" --target "$target" --host "$(host_tag)")
  local inc
  for inc in "$@"; do
    args+=(--include "$inc")
  done
  "$RESTIC_BIN" "${args[@]}"
  echo "restaurado em $target"
}

cmd_forget() {
  need_root
  load_env
  ensure_restic
  local d="${KEEP_DAILY:-0}" w="${KEEP_WEEKLY:-0}" m="${KEEP_MONTHLY:-0}"
  if [[ "$d" -eq 0 && "$w" -eq 0 && "$m" -eq 0 ]]; then
    echo "KEEP_* = 0 — nada a esquecer"
    exit 0
  fi
  local -a args=(forget -r "$RESTIC_REPOSITORY" --host "$(host_tag)" --prune --tag opbackup-linux)
  [[ "$d" -gt 0 ]] && args+=(--keep-daily "$d")
  [[ "$w" -gt 0 ]] && args+=(--keep-weekly "$w")
  [[ "$m" -gt 0 ]] && args+=(--keep-monthly "$m")
  "$RESTIC_BIN" "${args[@]}"
}

cmd="${1:-}"
shift || true
case "$cmd" in
  setup) cmd_setup "$@" ;;
  backup) cmd_backup ;;
  snapshots) cmd_snapshots "$@" ;;
  restore) cmd_restore "$@" ;;
  forget) cmd_forget ;;
  -h|--help|"") usage ;;
  *) echo "comando desconhecido: $cmd" >&2; usage ;;
esac
