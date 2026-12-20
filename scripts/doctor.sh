#!/usr/bin/env bash
# Read-only health check for this boilerplate: local tools, deploy.conf, SSH
# access, and the Raspberry Pi's Python/GPIO setup.
#   ./scripts/doctor.sh    (or: make doctor)
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

FAILED=0
ok() { printf '  \033[32mok\033[0m    %s\n' "$*"; }
warn() { printf '  \033[33mwarn\033[0m  %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m  %s\n' "$*"; FAILED=$((FAILED + 1)); }
section() { printf '\n%s\n' "$*"; }

finish() {
  if [[ "$FAILED" -gt 0 ]]; then
    printf '\n%d essential check(s) failed.\n' "$FAILED"
    exit 1
  fi
  printf '\nAll essential checks passed.\n'
  exit 0
}

section "Local machine"
for tool in ssh rsync; do
  if command -v "$tool" >/dev/null 2>&1; then
    ok "$tool found ($(command -v "$tool"))"
  else
    fail "$tool is not installed"
  fi
done
if command -v uv >/dev/null 2>&1; then
  ok "uv found ($(uv --version 2>/dev/null))"
else
  warn "uv not found - needed for 'make install', 'make test', 'make lint'"
fi

section "Deployment config (deploy.conf)"
if [[ ! -f deploy.conf ]]; then
  fail "deploy.conf missing - run: cp deploy.conf.example deploy.conf, then edit it"
  finish
fi
ok "deploy.conf exists"
set -a
# shellcheck disable=SC1091
source deploy.conf
set +a
RPI_HOST="${RPI_HOST:-}"
RPI_USER="${RPI_USER:-}"
RPI_PORT="${RPI_PORT:-22}"
RPI_DIR="${RPI_DIR:-iotnode}"
if [[ -n "$RPI_HOST" ]]; then ok "RPI_HOST=$RPI_HOST"; else fail "RPI_HOST is empty"; fi
if [[ -n "$RPI_USER" ]]; then ok "RPI_USER=$RPI_USER"; else fail "RPI_USER is empty"; fi
if [[ "$RPI_DIR" == "~"* ]]; then
  fail "RPI_DIR must be relative to the home directory or absolute (no '~'): $RPI_DIR"
else
  ok "RPI_DIR=$RPI_DIR (RPI_PORT=$RPI_PORT)"
fi
[[ "$FAILED" -eq 0 ]] || finish

SSH_OPTS=(
  -p "$RPI_PORT"
  -o BatchMode=yes
  -o ConnectTimeout=8
  -o ControlMaster=auto
  -o "ControlPath=$HOME/.ssh/cm-%r@%h:%p"
  -o ControlPersist=60
)
TARGET="$RPI_USER@$RPI_HOST"
remote() { ssh "${SSH_OPTS[@]}" "$TARGET" "$@" 2>/dev/null; }

section "Raspberry Pi ($TARGET)"
if remote true; then
  ok "passwordless SSH login works ($(remote 'echo "$(id -un)@$(hostname)"'))"
else
  fail "cannot SSH to $TARGET - check host/port in deploy.conf and run: ssh-copy-id -p $RPI_PORT $TARGET"
  finish
fi

if remote 'command -v rsync >/dev/null'; then
  ok "rsync is installed on the Pi"
else
  fail "rsync missing on the Pi - run: sudo apt install -y rsync"
fi

if remote 'command -v python3 >/dev/null'; then
  ok "python3 on the Pi: $(remote 'python3 -V 2>&1')"
else
  fail "python3 not found on the Pi"
  finish
fi

if remote "test -d '$RPI_DIR'"; then
  ok "project directory exists on the Pi: ~/$RPI_DIR"
else
  warn "project not deployed yet (~/$RPI_DIR missing) - run: make deploy"
fi

PY="$RPI_DIR/.venv/bin/python"
if remote "test -x '$PY'"; then
  ok "project virtualenv found: ~/$PY ($(remote "'$PY' -c 'import sys; print(sys.version.split()[0])'"))"
else
  PY="python3"
  warn "virtualenv not found - run 'make deploy' to create it (falling back to system python3 for checks)"
fi

if remote "'$PY' -c 'import gpiozero'"; then
  ok "gpiozero importable: $(remote "'$PY' -c 'import gpiozero; print(gpiozero.__file__)'")"
else
  fail "gpiozero not importable - on the Pi run: sudo apt install -y python3-gpiozero"
fi

if remote "'$PY' -c 'import debugpy'"; then
  ok "debugpy importable (needed for 'make debug')"
else
  warn "debugpy not installed - optional, for 'make debug' run: $PY -m pip install --user debugpy"
fi

if remote 'sudo -n true'; then
  ok "passwordless sudo works (needed for 'make service-install')"
else
  warn "sudo requires a password - 'make service-install' will ask for it over SSH"
fi

if remote 'command -v systemctl >/dev/null'; then
  if remote 'systemctl list-unit-files iotnode.service >/dev/null 2>&1 && systemctl is-active --quiet iotnode'; then
    ok "systemd service 'iotnode' is active"
  else
    warn "systemd service 'iotnode' is not installed/running - use: make service-install"
  fi
else
  warn "systemctl not found on the Pi - service targets are unavailable"
fi

finish
