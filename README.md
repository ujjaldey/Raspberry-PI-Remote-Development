# Raspberry Pi IoT Boilerplate: Python GPIO Development Over SSH

A ready-to-fork **Raspberry Pi IoT starter template** in Python. Write and test your code
on a Mac (or Linux) machine, and run it on a headless Raspberry Pi using the Pi's own
Python interpreter over SSH — with **remote run**, **remote breakpoints (debugpy)**,
**rsync auto-deploy**, **systemd service install**, and **pytest tests that run without
hardware**. No PyCharm required, no code editing on the Pi.

The bundled demo blinks an LED on **BCM GPIO27 every 500 ms** and streams a JSON log line
for every toggle back to the terminal where you ran `make run`.

> **Keywords:** Raspberry Pi IoT boilerplate · Python GPIO template · Raspberry Pi remote
> development over SSH · remote Python interpreter without PyCharm · rsync deploy to
> Raspberry Pi · gpiozero starter project · debugpy remote debugging over SSH · systemd
> service for Raspberry Pi Python app · macOS to Raspberry Pi workflow · headless
> Raspberry Pi development · Raspberry Pi Zero 2 W · IoT project template.

## Table of contents

- [What is this?](#what-is-this)
- [Features](#features)
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Getting started](#getting-started)
- [Everyday commands](#everyday-commands)
- [When does my code get to the Pi?](#when-does-my-code-get-to-the-pi)
- [Configuration](#configuration)
- [Make it your own](#make-it-your-own)
- [Remote debugging with breakpoints](#remote-debugging-with-breakpoints)
- [Run as a systemd service](#run-as-a-systemd-service)
- [Hardware wiring](#hardware-wiring)
- [How to tell it is really running on the Pi](#how-to-tell-it-is-really-running-on-the-pi)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Project layout](#project-layout)
- [Tested with](#tested-with)
- [License](#license)

## What is this?

Most Raspberry Pi tutorials assume you edit files on the Pi itself. This template flips
that around: your laptop stays the source of truth, and a handful of small shell scripts
turn SSH into a "remote Python interpreter" that any editor and any terminal can use.

- **Mac/Linux side:** edit, run unit tests (`pytest`), lint (`ruff`), deploy and debug.
- **Raspberry Pi side:** runs the real code on real GPIO through `gpiozero`, either in
  the foreground or as a `systemd` service.

It works with any Raspberry Pi running Raspberry Pi OS (tested with Raspbian 11 bullseye
and Python 3.9 on a Raspberry Pi Zero 2 W), and with any dev machine that has `ssh`,
`rsync` and `bash` (macOS, Linux, WSL).

## Features

- **Remote run from your laptop** — `make run` rsyncs the code to the Pi and executes it
  with the Pi's virtualenv Python (`python -m pi_app`); logs stream to your console.
- **Remote debugging** — `make debug` starts `debugpy` on the Pi, forwards port 5678 over
  SSH, and waits for your debugger. A `.vscode/launch.json` with the right `pathMappings`
  is generated automatically, so local breakpoints bind on the Pi.
- **Hardware abstraction with a simulated backend** — all GPIO lives behind a tiny
  `Hardware` protocol. `SimulatedHardware` lets the whole app run on macOS and in CI;
  `GpioHardware` (gpiozero) is only imported on the Pi.
- **Works without `python3-venv`** — creates the Pi virtualenv with `--without-pip
  --system-site-packages` and reuses the preinstalled `gpiozero`; falls back to system
  `python3` if needed.
- **systemd service** — `make service-install` installs a unit that starts on boot and
  restarts on failure; `make logs` follows `journalctl`.
- **Health check** — `make doctor` verifies your tools, SSH key login, Pi Python,
  `gpiozero`, `debugpy`, sudo and the service in one read-only pass.
- **CI ready** — GitHub Actions workflow runs lint and tests; pytest suite has zero
  hardware dependencies.
- **No lock-in** — plain `bash`, `make`, `rsync`, `ssh`. Works with VS Code, Neovim, or
  just a terminal.

## How it works

```text
   Your laptop (source of truth)                 Headless Raspberry Pi
┌────────────────────────────────┐            ┌──────────────────────────────────┐
│  src/pi_app/*.py   tests/     │            │  /home/pi/<project>/             │
│  Makefile  scripts/            │  rsync -az │    src/  scripts/  deploy/       │
│                                │ ─────────► │    .venv/bin/python (Pi's venv)  │
│  make run / debug / script     │            │           │                      │
│        │  ssh + tunnel         │            │           ▼                      │
│        └────────────────────────┼──────────► │  scripts/rpi/run.sh              │
│                                │  stdout    │    └─ python -m pi_app          │
│  logs appear here  ◄───────────┼────────────│          └─ gpiozero ─► GPIO27   │
└────────────────────────────────┘  / stderr  └──────────────────────────────────┘
```

| Piece | Role |
| --- | --- |
| `scripts/deploy.sh` | rsync project → Pi (changed files only, `--delete`), runs Pi-side bootstrap, refreshes local `.vscode/` from `editors/vscode/` and `deploy.conf` |
| `scripts/remote.sh` | Mac-side entry: `run`, `simulate`, `script`, `python`, `debug`, `debug-script`, `logs`, `status`, `restart`, `stop`, `service-install`, `ssh` |
| `scripts/rpi/*.sh` | Pi-side helpers: resolve interpreter (`python.sh`), run app (`run.sh`), debugpy (`debug.sh`), venv setup (`bootstrap.sh`), systemd (`install-service.sh`) |
| `src/pi_app/` | Your Python app: `app.py` (config/CLI/loop) + `hardware.py` (simulated + GPIO backends) |
| `deploy/pi_app.service` | systemd unit template |

## Requirements

| Where | Needs |
| --- | --- |
| Dev machine (macOS / Linux / WSL) | `bash`, `ssh`, `rsync`, `make`; [`uv`](https://docs.astral.sh/uv/) for local tests/lint (or replace `UV` in the `Makefile` with `python3 -m`) |
| Raspberry Pi | Raspberry Pi OS, `ssh` with key-based login, `rsync`, `python3` (3.9+), `gpiozero` (preinstalled on Raspberry Pi OS; else `sudo apt install -y python3-gpiozero`) |
| Optional | `debugpy` on the Pi for `make debug`; passwordless `sudo` on the Pi for `make service-install` |

`python3-venv` is **not** required on the Pi.

## Getting started

### Before you begin

You need:

- [ ] A Raspberry Pi running Raspberry Pi OS (bullseye or newer), powered on and on the
      same network as your laptop.
- [ ] SSH enabled on the Pi and its hostname or IP address (for example
      `raspberrypi.local`). Find it with `hostname -I` on the Pi or from your router.
- [ ] The username you log in to the Pi with (often `pi`, but any user works).
- [ ] A laptop with `bash`, `ssh`, `rsync`, `make`, `git`, and [`uv`](https://docs.astral.sh/uv/)
      (`curl -LsSf https://astral.sh/uv/install.sh | sh`, or `brew install uv`).
- [ ] Optional: `debugpy` on the Pi for remote breakpoints, and passwordless `sudo` on
      the Pi for `make service-install`. Neither is required to run the demo.
- [ ] Optional: an LED + 220–330 Ω resistor on GPIO27 (see [Hardware wiring](#hardware-wiring)).
      Without it, `make run` still works and logs every blink.

> The commands below use `pi@raspberrypi.local` as placeholders — substitute your own
> username and host/IP everywhere.

### Step 1 — Get the project

Use this repository as a GitHub template (**Use this template**), fork it, or clone it
directly from `git@github.com:ujjaldey/Raspberry-PI-Remote-Development.git`:

```bash
git clone git@github.com:ujjaldey/Raspberry-PI-Remote-Development.git my-iot-project
cd my-iot-project
```

If you forked or templated it, clone **your** fork instead (replace the URL). The SSH
clone URL is used because this workflow already needs an SSH key on your GitHub account.

### Step 2 — Enable passwordless SSH to the Pi (once)

```bash
ssh-keygen -t ed25519                # only if you don't already have a key
ssh-copy-id pi@raspberrypi.local     # your user@host (or IP)
ssh pi@raspberrypi.local hostname    # must print the Pi's hostname without a password prompt
```

If `ssh-copy-id` is not available, append `~/.ssh/id_ed25519.pub` to
`~/.ssh/authorized_keys` on the Pi. Tip: adding a `Host` alias in `~/.ssh/config` works
too — put that alias in `RPI_HOST`.

### Step 3 — Configure your Pi connection (once)

```bash
cp deploy.conf.example deploy.conf
$EDITOR deploy.conf
```

`deploy.conf` is git-ignored, so your host/user details are never committed:

| Setting | Example | Meaning |
| --- | --- | --- |
| `RPI_HOST` | `raspberrypi.local` | Hostname, IP, or SSH config alias |
| `RPI_USER` | `pi` | Login user on the Pi |
| `RPI_PORT` | `22` | SSH port |
| `RPI_DIR` | `iotnode` | Project directory on the Pi, relative to the user's home (or absolute; no `~`) |

### Step 4 — Install local tools, run the checks and the tests on your laptop

```bash
make install    # uv sync --extra dev — creates the laptop venv with pytest + ruff
make doctor     # read-only check: tools, deploy.conf, SSH, Pi Python, gpiozero, debugpy, sudo
make test       # 10 pytest tests with simulated hardware — no Pi needed
make lint       # ruff check + format check
```

What success looks like:

```text
$ make test
10 passed in 0.05s

$ make doctor
...
Raspberry Pi (pi@raspberrypi.local)
  ok    passwordless SSH login works (pi@raspberrypi)
  ok    rsync is installed on the Pi
  ok    python3 on the Pi: Python 3.9.2
  ok    gpiozero importable: /usr/lib/python3/dist-packages/gpiozero/__init__.py
  ok    passwordless sudo works (needed for 'make service-install')
All essential checks passed.
```

If `make doctor` reports a failure, each line names the fix (also see
[Troubleshooting](#troubleshooting)). You can develop and test without a Pi at all using
`make test` and `make run-local`.

### Step 5 — Deploy and run on the Pi

```bash
make run
```

This single command rsyncs the project to the Pi, prepares the Pi virtualenv, and runs
`python -m pi_app` with the **Pi's** Python — the LED on BCM GPIO27 starts blinking every
500 ms and log lines stream back into this terminal:

```text
==> Syncing /path/to/my-iot-project -> pi@raspberrypi.local:iotnode
==> Preparing the virtualenv on the Pi
--> Interpreter: /home/pi/iotnode/.venv/bin/python (Python 3.9.2), gpiozero 1.6.2
==> Updating local editor config in .vscode/ (VS Code optional; git-ignored)
2026-12-21 10:29:44 WARNING pi_app.hardware: DHT22 unavailable (No module named 'adafruit_dht'); using simulated temperature
2026-12-21 10:29:44 INFO pi_app: starting on raspberrypi: python=/home/pi/iotnode/.venv/bin/python pid=13034 mode=blink pin=GPIO27 interval=0.5s threshold=25.0C
2026-12-21 10:29:44 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":true,"temperature_c":23.25,"threshold_c":25.0}
2026-12-21 10:29:45 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":false,"temperature_c":23.5,"threshold_c":25.0}
2026-12-21 10:29:45 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":true,"temperature_c":23.75,"threshold_c":25.0}
```

Check that `"host"` is your Pi's hostname and that the Python path is on the Pi — that
proves the code ran on the Pi, not on the laptop. Press `Ctrl-C` to stop; the app shuts
down cleanly and turns the LED off.

### Step 6 — Next steps

- **Verify GPIO on its own:** `make deploy && make script ARGS="examples/gpio_check.py"`.
- **Debug with breakpoints:** `make debug` in one terminal, then attach with VS Code
  ("Attach to Pi (pi_app)") — see [Remote debugging](#remote-debugging-with-breakpoints).
- **Try options:** `make run ARGS="--interval 1"`, `make run ARGS="--led-pin 17"`,
  `make run ARGS="--no-blink --threshold 24"`, `make run ARGS="--once --simulate"`.
- **Run at boot as a service:** `make service-install`, then `make logs`.
- **Write your own code:** see [Make it your own](#make-it-your-own).

## Everyday commands

Run everything from the project folder on your laptop (`make help` lists all targets).

| Command | What it does |
| --- | --- |
| `make run [ARGS=...]` | Sync to the Pi, then run the app **on the Pi** in the foreground |
| `make run ARGS="--once --simulate"` | One simulated cycle, executed on the Pi |
| `make run ARGS="--interval 1"` | Slower blink (1 s on / 1 s off) |
| `make run ARGS="--led-pin 17"` | Blink a different BCM GPIO |
| `make run ARGS="--no-blink --threshold 24"` | Threshold mode: LED on while temperature ≥ 24 °C |
| `make blink [ARGS=...]` | Same as `make run --blink ...` |
| `make run-local` | Run on the laptop with simulated LED (no GPIO, no Pi) |
| `make script ARGS="examples/gpio_check.py 27"` | Run any `.py` file from this project on the Pi (no sync; run `make deploy` first) |
| `make python ARGS="-c 'import sys; print(sys.version)'"` | Run the Pi's Python directly |
| `make debug [ARGS=...]` | Sync, start the app under `debugpy` on the Pi, wait for a debugger |
| `make debug-script ARGS="examples/gpio_check.py"` | Same, for any project `.py` file |
| `make deploy` | Sync + prepare the Pi virtualenv (no run) |
| `make run-remote [ARGS=...]` | Run the already-deployed code on the Pi (no sync) |
| `make simulate` | Run the already-deployed app with `--simulate` |
| `make doctor` | Check tools, config, SSH, Pi Python, `gpiozero`, `debugpy`, sudo, service |
| `make test` / `make lint` / `make format` | Local pytest / ruff check + format check / auto-format |
| `make service-install` | Sync, install/update the systemd unit, enable at boot, (re)start |
| `make logs` / `status` / `restart` / `stop` | systemd service management on the Pi |
| `./scripts/remote.sh ssh "<cmd>"` | Run any shell command on the Pi |

Raw Mac-side runner: `./scripts/remote.sh <run|simulate|script|python|debug|debug-script|deploy-less commands...> [args]`.

## When does my code get to the Pi?

Nothing watches your files: saving on the laptop does not sync by itself. Sync happens
as part of the commands that need fresh code:

| Command | Syncs first? | Then |
| --- | --- | --- |
| `make run`, `make blink` | ✅ | runs on the Pi in the foreground |
| `make debug`, `make debug-script` | ✅ | starts debugpy on the Pi |
| `make service-install` | ✅ | installs/restarts the systemd service with the new code |
| `make deploy` | ✅ | just syncs + prepares the venv |
| `make run-remote`, `make simulate` | ❌ | runs whatever was last synced |
| `make script`, `make python` | ❌ | runs whatever was last synced |
| `make logs`, `status`, `restart`, `stop` | ❌ | service management only |

`rsync --delete` mirrors the project, so deleted/renamed files on the laptop are removed
on the Pi too. Not synced: `.venv/`, `__pycache__/`, `.git/`, `.github/`, `.vscode/`,
`editors/`, `tests/`, caches, `deploy.conf`, `.env*`, `.DS_Store`. A running service keeps the old
code until `make service-install` (or `make deploy && make restart`).

For true sync-on-save, run `fswatch -o src | xargs -n1 make deploy` (macOS with
`brew install fswatch`) and restart the service, or edit on the Pi with VS Code Remote-SSH.

## Configuration

Settings come from environment variables (`IOT_*`) or CLI flags; flags win.

| Env var | Flag | Default | Meaning |
| --- | --- | --- | --- |
| `IOT_LED_PIN` | `--led-pin` | `27` | BCM GPIO number for the LED |
| `IOT_INTERVAL` | `--interval` | `0.5` | seconds between LED toggles (or readings in threshold mode) |
| `IOT_BLINK` | `--blink` / `--no-blink` | `1` | blink each cycle; `--no-blink` makes the LED follow the temperature threshold |
| `IOT_THRESHOLD_C` | `--threshold` | `25.0` | threshold mode: LED turns on at/above this temperature (°C) |
| `IOT_SIMULATE` | `--simulate` / `--no-simulate` | `0` | use simulated hardware instead of GPIO |
| `IOT_DHT_PIN` | | `4` | BCM GPIO for the optional DHT22 data pin |

- **Blink mode (default):** LED on for `interval` s, off for `interval` s; each toggle is
  logged as JSON with `"host"`, `"pin"`, `"led"`.
- **Threshold mode (`--no-blink`):** LED is on while the reading is ≥ `threshold`.
- **Service settings:** edit the `Environment=` lines in `deploy/pi_app.service`, then
  `make service-install`.
- **Connection settings:** `deploy.conf` (`RPI_HOST`, `RPI_USER`, `RPI_PORT`, `RPI_DIR`).

## Make it your own

### 1. Rename the project (optional)

`pi_app` is only a generic placeholder name for the demo package — nothing outside this
repository depends on it. To rename it to something meaningful (for example `greenshed`),
run from the repository root:

```bash
git mv src/pi_app src/greenshed
git mv deploy/pi_app.service deploy/greenshed.service
git grep -l pi_app | xargs sed -i '' 's/pi_app/greenshed/g'   # macOS sed; drop '' on Linux
uv lock && make install && make test && make lint
make deploy    # regenerates .vscode/ for the new name; deploys to the Pi
```

The script entry point (`[project.scripts]` in `pyproject.toml`), the import package,
the systemd unit name and the docs all follow the same single name, so one replace is
enough. If you already installed a service under the old name, remove the old unit once:

```bash
./scripts/remote.sh ssh 'sudo systemctl disable --now pi_app; sudo rm -f /etc/systemd/system/pi_app.service; sudo systemctl daemon-reload'
```

### 2. Add your own hardware

Keep hardware behind the small `Hardware` protocol in `src/pi_app/hardware.py` so the
app still runs (and is testable) on your laptop:

```python
# src/pi_app/hardware.py — add what you need to the protocol and both backends
class Hardware(Protocol):
    def read_temperature(self) -> float: ...
    def set_led(self, on: bool) -> None: ...

    # def set_relay(self, on: bool) -> None: ...
```

- Put laptop/CI-safe fakes in `SimulatedHardware` (keep them deterministic).
- Put `gpiozero` imports inside `GpioHardware.__init__` (lazy import keeps macOS working).
- Add logic to `read_once()` / `run()` in `src/pi_app/app.py` and CLI flags/env vars to
  `Config` / `parse_args`.
- Add a test in `tests/test_app.py` using a stub like `StubHardware` — no Pi needed.
- Run `make test`, then `make run` on the Pi. Start from `examples/gpio_check.py` to
  confirm wiring and pin numbering before changing app code.

### 3. Add Python packages

- **Laptop:** `uv add <package>` (or list under `dependencies` in `pyproject.toml`).
- **Pi:** the project virtualenv is `/home/pi/<project>/.venv`. Install optional Pi-only
  packages with the Pi's pip, e.g. the DHT22 driver:
  `./scripts/remote.sh python -m pip install --user adafruit-circuitpython-dht`
  (installs into `~/.local`, visible from the venv). Keep Pi-only packages out of the
  laptop runtime — tests run without them.

### 4. Repository settings for discoverability

- **GitHub About / description:** "Raspberry Pi IoT boilerplate: develop Python GPIO
  apps on your Mac and run/debug them on a headless Raspberry Pi over SSH."
- **GitHub topics:** `raspberry-pi`, `raspberry-pi-zero-2-w`, `iot`, `python`, `gpio`,
  `gpiozero`, `remote-development`, `remote-interpreter`, `ssh`, `rsync`, `systemd`,
  `debugpy`, `vs-code`, `boilerplate`, `template`, `raspbian`, `iot-projects`.
- **Publish checklist:** `LICENSE` present (MIT), `README.md` describes getting started,
  `deploy.conf` and other local files are ignored (check with `git status`), CI workflow
  green, GitHub "Template repository" enabled if you want others to click **Use this
  template**.
- Update the git remote and push; the CI workflow (`.github/workflows/ci.yml`) runs lint
  and tests on every push/PR.

## Remote debugging with breakpoints

No PyCharm needed — this is the "remote interpreter" debugging experience with `debugpy`:

1. In a terminal on your laptop: `make debug` (or
   `make debug-script ARGS="examples/gpio_check.py"`). It deploys, starts `debugpy` on the
   Pi listening on `127.0.0.1:5678`, opens an SSH tunnel `localhost:5678 → Pi:5678`, and
   waits for a debugger.
2. **VS Code:** open the project folder on your laptop and start the **"Attach to Pi
   (pi_app)"** launch configuration. VS Code is optional: its config lives in the tracked
   templates `editors/vscode/` (`tasks.json`, `extensions.json`), and `make deploy`
   copies them into a git-ignored `.vscode/` folder and generates `launch.json` with
   `pathMappings` (local root ↔ Pi project folder). Breakpoints set in local `src/` files
   then bind to the real files on the Pi. Tasks (`Ctrl+Shift+B`) cover deploy, run, start
   debug server, service-install and local tests.
3. **Other DAP clients** (Neovim `nvim-dap`, Emacs, etc.): attach to `127.0.0.1:5678` and
   map local project root ↔ the Pi project folder.

Use `DEBUG_PORT=5679 make debug` if 5678 is busy; `make deploy` rewrites `launch.json` to
match. This flow was verified end-to-end on a real Pi with a DAP client: breakpoint hit on
the Pi, stack frame mapped back to the local path, variable inspection and `continue`.

## Run as a systemd service

```bash
make service-install   # sync + install unit + enable at boot + start/restart now
make logs              # follow journalctl -u pi_app
make status            # systemctl status on the Pi
make restart
make stop
```

The generated unit runs as the SSH user, restarts on failure, and points at
`scripts/rpi/run.sh` inside the deployed project. Install needs `sudo` on the Pi; with
passwordless sudo it is non-interactive. Remove it with:

```bash
./scripts/remote.sh ssh 'sudo systemctl disable --now pi_app && sudo rm /etc/systemd/system/pi_app.service && sudo systemctl daemon-reload'
```

## Hardware wiring

- **LED (default demo):** GPIO27 (physical pin 13) → ~220–330 Ω resistor → LED anode
  (long leg); LED cathode (short leg) → GND (physical pin 9).
  Use another free pin with `--led-pin <BCM number>` or `IOT_LED_PIN`.
- **Optional DHT22 temperature sensor:** data → GPIO4 (physical pin 7), VCC → 3.3 V, GND →
  GND, 10 kΩ pull-up between data and 3.3 V. Without the sensor (or its driver) the app
  logs one warning and uses a simulated temperature — blinking and GPIO still run on real
  hardware.

## How to tell it is really running on the Pi

- Every cycle carries `"host"`, and the startup line prints the interpreter path, PID,
  mode and pin: `starting on raspberrypi: python=/home/pi/pi_app/.venv/bin/python
  pid=1234 mode=blink pin=GPIO27 interval=0.5s`. Your Pi's hostname + a `/home/<user>/...`
  interpreter path means the Pi ran it.
- `make python ARGS="-c 'import socket, sys; print(socket.gethostname(), sys.executable)'"`
  prints the Pi's hostname and interpreter path.
- While `make run` is active: `./scripts/remote.sh ssh 'pgrep -af "[p]ython -m pi_app"'`
  shows the process on the Pi; `pgrep -fl pi_app` on the laptop shows nothing.
- A real run (without `--simulate`) only works on the Pi: the laptop has no `gpiozero`.
- On the Pi, `raspi-gpio get 27` while blinking alternates `level=1 func=OUTPUT` /
  `level=0 func=OUTPUT` every 500 ms.
- For the service, `make status` and `make logs` read `systemd`/`journalctl` on the Pi.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Set RPI_HOST in deploy.conf` | `cp deploy.conf.example deploy.conf` and fill in host/user |
| SSH asks for a password or `Permission denied` | `ssh-copy-id pi@<host>`; check `RPI_HOST`/`RPI_PORT`; verify with `ssh -p <port> <user>@<host> true` |
| `Host key verification failed` | `ssh <user>@<host>` once interactively and accept the fingerprint |
| `rsync: command not found` on the Pi | `sudo apt install -y rsync` on the Pi |
| `python3 -m venv` fails on the Pi | Not needed: bootstrap uses `--without-pip --system-site-packages` and falls back to system `python3` |
| `gpiozero is not installed` | `sudo apt install -y python3-gpiozero` on the Pi (or pass `--simulate`) |
| `debugpy is not installed` when running `make debug` | `./scripts/remote.sh python -m pip install --user debugpy` |
| `bind [127.0.0.1]:5678: Address already in use` | Another debug session is running, or use `DEBUG_PORT=5679 make debug` |
| `make service-install` asks for a password | Sudo on the Pi wants a password; run it in a terminal that can answer the prompt, or configure passwordless sudo for that user |
| LED does not blink | Check wiring/polarity and BCM vs board pin numbering; run `make script ARGS="examples/gpio_check.py 27"`; confirm the pin with `--led-pin` |
| Logs show `DHT22 unavailable` | Expected without the sensor/driver; temperature comes from the simulated fallback, LED is still real GPIO |
| `ModuleNotFoundError: No module named 'pi_app'` on the Pi | Run through `scripts/rpi/run.sh` / `make run`, or set `PYTHONPATH=src` |
| `make run` exits immediately after deploy | The Pi-side error is printed above; run `make doctor` for a full check |

## FAQ

**Is this a Python project?**
Yes — the app, tests and packaging are pure Python (`pyproject.toml`, `src/pi_app/`,
`tests/`). The shell scripts are only deployment/SSH/systemd glue.

**Do I need a Raspberry Pi to work on the project?**
No. `make test`, `make lint` and `make run-local` use simulated hardware on your laptop.
You only need the Pi for real GPIO.

**Do I need PyCharm or any IDE?**
No. Everything works from a terminal via `make` / `scripts/remote.sh`. If you use VS Code,
`make deploy` prepares tasks, recommended extensions and a launch configuration for you;
any other DAP client can attach to `debugpy` too.

**What is `pi_app`? Do I have to keep that name?**
`pi_app` is just the placeholder name of the demo package (`src/pi_app/`, `python -m
pi_app`, systemd unit `pi_app.service`). Keep it or rename it in one pass — see
[Rename the project](#1-rename-the-project-optional).

**Why is there no `.vscode/` folder in the repository?**
Because this is an editor-agnostic boilerplate. VS Code templates live in
`editors/vscode/` (tracked), and `make deploy` copies them into a git-ignored `.vscode/`
folder together with a generated `launch.json` that contains your Pi's path. Nothing
VS Code-specific is forced on people who use another editor, and no machine-specific
paths are committed. Delete `.vscode/` any time; the next `make deploy` recreates it.

**Does `make deploy` send my secrets or local config to the Pi?**
No. `deploy.conf`, `.env*`, `.venv/`, `.git/`, tests, caches and `.vscode/` are excluded
from rsync, and `deploy.conf`/`.env*` are git-ignored.

**How do I share my own version with others?**
Push it to GitHub, keep `LICENSE` and `README.md` updated, and set the repository
description and topics — see
[Repository settings for discoverability](#4-repository-settings-for-discoverability).
The included CI workflow runs lint and tests on every push.

**Does it work on macOS, Linux and Windows?**
macOS and Linux are the primary targets (bash). On Windows use WSL. The Pi side is
standard Raspberry Pi OS.

**Which Python versions are supported?**
The code targets Python 3.9+ because Raspberry Pi OS bullseye ships 3.9; development on
newer versions works and `ruff` is configured for `py39`.

**Will saving a file automatically deploy it?**
No. `make run`, `make debug` and `make service-install` sync before running. Use `make
deploy` to sync only, or a watcher such as `fswatch`.

**Can I use a Pi 4, Pi 5 or a different board?**
Yes — the scripts only assume SSH, `rsync`, `python3` and `gpiozero`. Pick a free BCM pin
with `--led-pin`.

**How do I uninstall the service?**
See [Run as a systemd service](#run-as-a-systemd-service) for the one-line removal.

## Project layout

```text
src/pi_app/
  __main__.py     `python -m pi_app` entry point
  app.py          Config, CLI, read_once(), run loop, JSON logging
  hardware.py     Hardware protocol, SimulatedHardware, GpioHardware (gpiozero)
tests/
  test_app.py     pytest suite with stub/simulated hardware (runs on laptop/CI)
examples/
  gpio_check.py   prints Pi/Python/GPIO info and pulses GPIO27 once (0.5 s)
scripts/
  deploy.sh       laptop → Pi rsync + bootstrap + refresh local .vscode/ from editors/vscode/
  remote.sh       laptop → Pi commands (run, script, python, debug, logs, service-install, ssh, ...)
  doctor.sh       read-only health check (make doctor)
  rpi/            scripts that execute ON the Pi:
    python.sh       run the Pi's Python (venv if present, else system python3) with src/ on PYTHONPATH
    run.sh          python.sh -m pi_app
    debug.sh        python.sh under debugpy, waiting for a client
    bootstrap.sh    create venv / check gpiozero
    install-service.sh  render + install the systemd unit
deploy/
  pi_app.service  systemd unit template
editors/vscode/
  tasks.json, extensions.json   optional VS Code templates (tracked, editor-agnostic repo)
.vscode/                        generated locally by deploy.sh, git-ignored (never committed)
.github/workflows/ci.yml        lint + tests on push/PR
deploy.conf.example             template for your Pi connection (copy to deploy.conf)
llms.txt                        compact summary for AI agents
Makefile                        one-liner commands (make help)
pyproject.toml, uv.lock         packaging, deps and tool config
LICENSE                         MIT
```

## Tested with

Raspberry Pi Zero 2 W running Raspbian 11 bullseye (`armv7l`), Python 3.9.2, gpiozero
1.6.2, debugpy 1.8.21, passwordless SSH and sudo; dev machine macOS (Apple Silicon) with
uv. On that setup the following were verified end-to-end: rsync deploy, remote run in the
Pi's virtualenv, real GPIO toggling on GPIO27 (confirmed with `raspi-gpio get 27`),
remote breakpoint hit over `debugpy` + SSH tunnel, and systemd service start/logging.

## License

[MIT](LICENSE) © 2026 Ujjal Dey — free to use, modify and redistribute; attribution is
appreciated. See [LICENSE](LICENSE) for the full text.
