#!/usr/bin/env bash
# Runs the Pi's Python interpreter with the project's src/ on PYTHONPATH.
# Uses the project virtualenv if present, otherwise the system python3.
#   ./scripts/rpi/python.sh --version
#   ./scripts/rpi/python.sh -c 'import gpiozero, sys; print(gpiozero.__file__, sys.version)'
#   ./scripts/rpi/python.sh some_script.py
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PYTHON="$ROOT/.venv/bin/python"
[[ -x "$PYTHON" ]] || PYTHON="$(command -v python3)"

export PYTHONPATH="$ROOT/src${PYTHONPATH:+:$PYTHONPATH}"
exec "$PYTHON" "$@"
