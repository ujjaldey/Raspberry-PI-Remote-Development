#!/usr/bin/env bash
# Run commands on the Raspberry Pi from this Mac (a lightweight stand-in for an
# IDE "remote interpreter" feature).
#   ./scripts/remote.sh <command> [args...]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -f deploy.conf ]]; then
  set -a
  # shellcheck disable=SC1091
  source deploy.conf
  set +a
fi

: "${RPI_HOST:?Set RPI_HOST in deploy.conf (copy deploy.conf.example and edit it)}"
: "${RPI_USER:?Set RPI_USER in deploy.conf (copy deploy.conf.example and edit it)}"
RPI_PORT="${RPI_PORT:-22}"
RPI_DIR="${RPI_DIR:-iotnode}"
DEBUG_PORT="${DEBUG_PORT:-5678}"

SSH_OPTS=(
  -p "$RPI_PORT"
  -o ControlMaster=auto
  -o "ControlPath=$HOME/.ssh/cm-%r@%h:%p"
  -o ControlPersist=60
)
TARGET="$RPI_USER@$RPI_HOST"

usage() {
  cat <<'EOF'
Usage: scripts/remote.sh <command> [args...]

Run / debug (uses the Pi's Python interpreter through scripts/rpi/python.sh):
  run [args...]             Run the app on the Pi in the foreground (args go to the app)
  simulate                  Run the app on the Pi in simulation mode (no GPIO access)
  script <path> [args...]   Run any .py file from this project on the Pi
  python [args...]          Run the Pi's Python directly (--version, -c '...', -m pip, ...)
  debug [args...]           Start the app under debugpy on the Pi and wait for an attach
  debug-script <path> [args...]  Same, for any .py file in this project
                            (tunnel: localhost:$DEBUG_PORT -> Pi 127.0.0.1:$DEBUG_PORT)

Service management (systemd on the Pi):
  logs                      Follow the systemd service logs
  status                    Show the systemd service status
  restart                   Restart the systemd service
  stop                      Stop the systemd service
  service-install           Install/update the systemd service on the Pi and (re)start it

Other:
  ssh <command>             Run an arbitrary shell command on the Pi
EOF
}

# Turn "$@" into a safely-quoted argument string (with a leading space when non-empty).
quote_args() {
  local quoted=""
  if [[ $# -gt 0 ]]; then
    printf -v quoted '%q ' "$@"
    quoted=" $quoted"
  fi
  printf '%s' "$quoted"
}

# Map a local project file path to its path relative to the project root on the Pi.
project_relpath() {
  local target="$1" abs
  if [[ ! -f "$target" ]]; then
    echo "No such file: $target" >&2
    exit 2
  fi
  abs="$(cd "$(dirname "$target")" && pwd)/$(basename "$target")"
  if [[ "$abs" != "$ROOT/"* ]]; then
    echo "$target is outside the project ($ROOT); only project files can be run on the Pi." >&2
    exit 2
  fi
  printf '%s' "${abs#"$ROOT"/}"
}

cmd="${1:-}"
shift || true

case "$cmd" in
  run)
    # -t gives the remote app a TTY so Ctrl-C is delivered as SIGINT.
    ssh -t "${SSH_OPTS[@]}" "$TARGET" \
      "cd '$RPI_DIR' && exec ./scripts/rpi/run.sh$(quote_args "$@")"
    ;;
  simulate)
    ssh -t "${SSH_OPTS[@]}" "$TARGET" \
      "cd '$RPI_DIR' && exec ./scripts/rpi/run.sh --simulate"
    ;;
  python)
    ssh -t "${SSH_OPTS[@]}" "$TARGET" \
      "cd '$RPI_DIR' && exec ./scripts/rpi/python.sh$(quote_args "$@")"
    ;;
  script)
    if [[ $# -eq 0 ]]; then
      echo "usage: remote.sh script <path> [args...]" >&2
      exit 2
    fi
    rel="$(project_relpath "$1")"
    shift
    ssh -t "${SSH_OPTS[@]}" "$TARGET" \
      "cd '$RPI_DIR' && exec ./scripts/rpi/python.sh '$rel'$(quote_args "$@")"
    ;;
  debug)
    echo "==> debugpy is starting on the Pi and waiting for a debugger on localhost:$DEBUG_PORT"
    echo "    VS Code: run the 'Attach to Pi' launch config. Other clients: attach to 127.0.0.1:$DEBUG_PORT."
    # The tunnel makes the Pi's localhost-only debug port reachable from the Mac.
    # No ControlMaster here: this connection owns the forwarded port and closes it
    # when the debug session ends.
    ssh -t -L "127.0.0.1:$DEBUG_PORT:127.0.0.1:$DEBUG_PORT" \
      -p "$RPI_PORT" -o ControlPath=none -o ExitOnForwardFailure=yes "$TARGET" \
      "cd '$RPI_DIR' && DEBUG_PORT='$DEBUG_PORT' exec ./scripts/rpi/debug.sh -m iotnode$(quote_args "$@")"
    ;;
  debug-script)
    if [[ $# -eq 0 ]]; then
      echo "usage: remote.sh debug-script <path> [args...]" >&2
      exit 2
    fi
    rel="$(project_relpath "$1")"
    shift
    echo "==> debugpy is starting on the Pi and waiting for a debugger on localhost:$DEBUG_PORT"
    echo "    VS Code: run the 'Attach to Pi' launch config. Other clients: attach to 127.0.0.1:$DEBUG_PORT."
    ssh -t -L "127.0.0.1:$DEBUG_PORT:127.0.0.1:$DEBUG_PORT" \
      -p "$RPI_PORT" -o ControlPath=none -o ExitOnForwardFailure=yes "$TARGET" \
      "cd '$RPI_DIR' && DEBUG_PORT='$DEBUG_PORT' exec ./scripts/rpi/debug.sh '$rel'$(quote_args "$@")"
    ;;
  logs)
    ssh "${SSH_OPTS[@]}" "$TARGET" "journalctl -u iotnode -f -n 50"
    ;;
  status)
    ssh "${SSH_OPTS[@]}" "$TARGET" "systemctl status iotnode --no-pager"
    ;;
  restart)
    ssh "${SSH_OPTS[@]}" "$TARGET" "sudo systemctl restart iotnode"
    ;;
  stop)
    ssh "${SSH_OPTS[@]}" "$TARGET" "sudo systemctl stop iotnode"
    ;;
  service-install)
    ssh "${SSH_OPTS[@]}" "$TARGET" "cd '$RPI_DIR' && ./scripts/rpi/install-service.sh"
    ;;
  ssh)
    if [[ $# -eq 0 ]]; then
      echo "remote.sh ssh needs a command" >&2
      exit 2
    fi
    ssh "${SSH_OPTS[@]}" "$TARGET" "$@"
    ;;
  help | -h | --help | "")
    usage
    ;;
  *)
    echo "Unknown command: $cmd" >&2
    usage
    exit 2
    ;;
esac
