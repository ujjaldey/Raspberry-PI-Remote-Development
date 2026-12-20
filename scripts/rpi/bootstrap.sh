#!/usr/bin/env bash
# Runs ON the Raspberry Pi (invoked by scripts/deploy.sh). Idempotent.
# Creates .venv reusing system packages (gpiozero etc.). Falls back to system
# python3 if a virtualenv cannot be created at all.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VENV="$ROOT/.venv"

if [[ ! -x "$VENV/bin/python" ]]; then
  rm -rf "$VENV"
  echo "--> Creating virtualenv at $VENV"
  # --without-pip: on Raspberry Pi OS ensurepip lives in the optional python3-venv
  # package, and we don't need pip inside the venv (code runs from source and
  # system packages are reused via --system-site-packages).
  if ! python3 -m venv --system-site-packages --without-pip "$VENV"; then
    echo "--> Could not create a virtualenv; scripts/rpi/run.sh will use system python3." >&2
    rm -rf "$VENV"
  fi
fi

PYTHON="$VENV/bin/python"
[[ -x "$PYTHON" ]] || PYTHON="$(command -v python3)"

if ! "$PYTHON" -c 'import gpiozero' >/dev/null 2>&1; then
  echo "--> gpiozero not found; installing it"
  "$PYTHON" -m pip install --quiet gpiozero
fi

echo "--> Interpreter: $PYTHON ($("$PYTHON" --version 2>&1)), gpiozero $(
  "$PYTHON" -c 'import importlib.metadata as m; print(m.version("gpiozero"))' 2>/dev/null || echo present
)"
