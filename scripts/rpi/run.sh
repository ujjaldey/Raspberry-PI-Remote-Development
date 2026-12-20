#!/usr/bin/env bash
# Runs the app (`python -m iotnode`) on the Pi with whichever interpreter is
# available: the project virtualenv if it exists, otherwise system python3.
# All arguments are forwarded to the app (default: blink LED on BCM GPIO27
# every 500 ms and log each toggle to stdout/stderr, which streams to the Mac).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
exec "$ROOT/scripts/rpi/python.sh" -m iotnode "$@"
