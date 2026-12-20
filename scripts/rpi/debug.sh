#!/usr/bin/env bash
# Runs the Pi's Python under debugpy, listening on 127.0.0.1 only. The Mac-side
# `scripts/remote.sh debug ...` forwards that port over SSH so a DAP client
# (VS Code, Neovim, etc.) can attach.
# Waits for a debugger to attach before running anything.
#   ./scripts/rpi/debug.sh -m iotnode --once --simulate
#   ./scripts/rpi/debug.sh some_script.py
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PYTHON="$ROOT/.venv/bin/python"
[[ -x "$PYTHON" ]] || PYTHON="$(command -v python3)"
PORT="${DEBUG_PORT:-5678}"

if ! "$PYTHON" -c 'import debugpy' >/dev/null 2>&1; then
  echo "debugpy is not installed for $PYTHON." >&2
  echo "Install it once with: $PYTHON -m pip install --user debugpy" >&2
  exit 1
fi

export PYTHONPATH="$ROOT/src${PYTHONPATH:+:$PYTHONPATH}"
exec "$PYTHON" -m debugpy --listen "127.0.0.1:$PORT" --wait-for-client "$@"
