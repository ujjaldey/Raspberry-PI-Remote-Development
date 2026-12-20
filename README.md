# Raspberry Pi Remote Dev Boilerplate

A small Python starter for Raspberry Pi GPIO projects (any model: Zero, Zero 2 W, 3, 4,
5, Compute Module) where you keep coding on your laptop (Mac, Linux or WSL) and run the
code on the Pi over SSH. No PyCharm needed:
`make run` copies the project over, runs it with the Pi's own Python, and prints the logs
back in your terminal. Out of the box it blinks an LED on BCM GPIO27 every 500 ms.

I put this together to get a PyCharm-style "remote interpreter" setup that works from a
plain terminal and from any editor. Everything it uses is free and open source: `bash`,
`ssh`, `rsync`, `make`, `uv`, `pytest`, `ruff`, `gpiozero`, and `debugpy` if you want
breakpoints.

**Contents:** [What you get](#what-you-get) · [How it works](#how-it-works) ·
[Requirements](#requirements) · [Getting started](#getting-started) ·
[Commands](#commands) · [Configuration](#configuration) ·
[Adding your own code](#adding-your-own-code) · [Debugging](#debugging) ·
[Running as a service](#running-as-a-service) · [Wiring](#wiring) ·
[Troubleshooting](#troubleshooting) · [FAQ](#faq) · [Project layout](#project-layout) ·
[Notes from testing](#notes-from-testing)

## What you get

- **`make run`** syncs the project to the Pi and runs `python -m pi_app` there. Logs
  stream straight to your terminal.
- **`make debug`** starts `debugpy` on the Pi, forwards port 5678 over SSH, and waits for
  your debugger. Breakpoints set in local files bind on the Pi.
- **`make test`** runs pytest on your laptop against simulated hardware, so you do not
  need the Pi to be online. CI does the same.
- **`make service-install`** installs a systemd unit so the app starts at boot.
- **`make doctor`** checks your tools, `deploy.conf`, SSH login and the Pi's Python setup.
- A small demo app: LED blink on BCM GPIO27 every 500 ms by default, or temperature
  threshold mode with `--no-blink` (optional DHT22 on GPIO4; falls back to a simulated
  reading if no sensor is attached).

## How it works

```text
   Your laptop (source of truth)                 Headless Raspberry Pi
┌────────────────────────────────┐            ┌──────────────────────────────────┐
│  src/pi_app/*.py   tests/      │            │  /home/pi/<project>/             │
│  Makefile  scripts/            │  rsync -az │    src/  scripts/  deploy/       │
│                                │ ─────────► │    .venv/bin/python (Pi's venv)  │
│  make run / debug / script     │            │           │                      │
│        │  ssh + tunnel         │            │           ▼                      │
│        └────────────────────────┼──────────► │  scripts/rpi/run.sh              │
│                                │  stdout    │    └─ python -m pi_app           │
│  logs appear here  ◄───────────┼────────────│          └─ gpiozero ─► GPIO27   │
└────────────────────────────────┘  / stderr  └──────────────────────────────────┘
```

- `scripts/deploy.sh` rsyncs the project to the Pi (changed files only), sets up the
  virtualenv if needed, and refreshes a local `.vscode/` folder.
- `scripts/remote.sh` is the laptop-side runner: `run`, `script`, `python`, `debug`,
  `logs`, `service-install`, `ssh` and a few more.
- `scripts/rpi/*.sh` are the small scripts that run on the Pi itself.
- `src/pi_app/` is the app: `app.py` for config, CLI and the loop; `hardware.py` for the
  simulated and real GPIO backends.
- `deploy/pi_app.service` is the systemd unit template.

## Requirements

- **Laptop:** `bash`, `ssh`, `rsync`, `make`, `git`, and [`uv`](https://docs.astral.sh/uv/)
  (or replace `UV` in the `Makefile` with `python3 -m`). `uv` fetches a current Python 3
  for the local venv automatically; anything from 3.9 to the latest release works.
- **Pi:** any Raspberry Pi with a 40-pin GPIO header, running Raspberry Pi OS with SSH
  and key login, `rsync`, Python 3.9+ (`python3`), and `gpiozero` (already on Raspberry
  Pi OS, otherwise `sudo apt install -y python3-gpiozero`).
- **Optional:** `debugpy` on the Pi for `make debug`, passwordless `sudo` for
  `make service-install`, and an LED + resistor on GPIO27 for the visible blink.

The Python code has no version-specific dependencies: it runs on Python 3.9 through 3.14
(tested on 3.14 on the laptop, 3.9.2 on the Pi; CI runs 3.9, 3.12 and 3.14). Whatever
`python3` your Raspberry Pi OS ships is fine. `python3-venv` is not needed on the Pi; the
bootstrap script works around it.

## Getting started

Commands below use `pi@raspberrypi.local` as placeholders. Use your own user and
hostname/IP.

**Before you start:** a Pi with Raspberry Pi OS on the same network, SSH enabled, and its
hostname or IP address at hand. On the laptop you need the tools listed above. If
`ssh pi@raspberrypi.local hostname` prints the hostname without asking for a password,
you are ready for step 2.

**1. Get the code.** Use this repo as a template on GitHub, fork it, or clone it:

```bash
git clone git@github.com:ujjaldey/Raspberry-PI-Remote-Development.git my-iot-project
cd my-iot-project
```

If you forked or templated it, clone your own copy instead. The SSH URL is used because
the workflow already needs an SSH key on GitHub.

**2. Set up SSH keys (once).**

```bash
ssh-keygen -t ed25519                # only if you don't have a key yet
ssh-copy-id pi@raspberrypi.local     # your user@host
ssh pi@raspberrypi.local hostname    # should print the name without a password prompt
```

**3. Point the scripts at your Pi (once).** `deploy.conf` is git-ignored, so your host and
username stay local.

```bash
cp deploy.conf.example deploy.conf
$EDITOR deploy.conf
```

| Setting | Example | Meaning |
| --- | --- | --- |
| `RPI_HOST` | `raspberrypi.local` | Hostname, IP, or an SSH config alias |
| `RPI_USER` | `pi` | Login user on the Pi |
| `RPI_PORT` | `22` | SSH port |
| `RPI_DIR` | `pi_app` | Folder on the Pi, relative to your home dir (or an absolute path, no `~`) |

**4. Check your laptop setup.**

```bash
make install    # uv sync --extra dev (pytest, ruff)
make doctor     # checks tools, deploy.conf, SSH, Pi Python, gpiozero, debugpy
make test       # 10 tests on simulated hardware, no Pi needed
```

`make doctor` prints one line per check starting with `ok`, `warn` or `FAIL`. If
something says `FAIL`, the line tells you what to fix (also see
[Troubleshooting](#troubleshooting)).

**5. Run it on the Pi.**

```bash
make run
```

This is what you should see in your terminal while the LED on GPIO27 blinks:

```text
==> Syncing /path/to/my-iot-project -> pi@raspberrypi.local:pi_app
==> Preparing the virtualenv on the Pi
--> Interpreter: /home/pi/pi_app/.venv/bin/python (Python 3.11), gpiozero 2.0.1
==> Updating local editor config in .vscode/ (VS Code optional; git-ignored)
2026-12-21 10:29:44 WARNING pi_app.hardware: DHT22 unavailable (No module named 'adafruit_dht'); using simulated temperature
2026-12-21 10:29:44 INFO pi_app: starting on raspberrypi: python=/home/pi/pi_app/.venv/bin/python pid=13034 mode=blink pin=GPIO27 interval=0.5s threshold=25.0C
2026-12-21 10:29:44 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":true,"temperature_c":23.25,"threshold_c":25.0}
2026-12-21 10:29:45 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":false,"temperature_c":23.5,"threshold_c":25.0}
2026-12-21 10:29:45 INFO pi_app: {"ts":"...","host":"raspberrypi","pin":27,"led":true,"temperature_c":23.75,"threshold_c":25.0}
```

`"host"` is the Pi's hostname and the Python path is inside `/home/pi/...`, so you know
the code ran on the Pi and not on your laptop. Press `Ctrl-C` to stop; the app shuts down
and turns the LED off.

If you do not have an LED wired up yet, `make run` still works and logs the same lines.
`make script ARGS="examples/gpio_check.py"` (after `make deploy`) prints the Pi's Python
and pin factory and pulses GPIO27 once.

**6. What next?**

- Breakpoints: `make debug`, then attach from VS Code (see [Debugging](#debugging)).
- Other blink speeds/pins: `make run ARGS="--interval 1"`, `make run ARGS="--led-pin 17"`.
- Temperature mode: `make run ARGS="--no-blink --threshold 24"`.
- Run at boot: `make service-install`, then `make logs`.
- Write your own code: see [Adding your own code](#adding-your-own-code).

## Commands

Run these from the project folder on your laptop. `make help` lists everything.

| Command | What it does |
| --- | --- |
| `make run [ARGS=...]` | Sync to the Pi, then run the app there in the foreground |
| `make run ARGS="--once --simulate"` | One simulated cycle, executed on the Pi |
| `make blink [ARGS=...]` | Same as `make run --blink ...` |
| `make run-local` | Run the app on the laptop with simulated hardware |
| `make script ARGS="examples/gpio_check.py 27"` | Run a project `.py` file on the Pi (no sync) |
| `make python ARGS="-c 'import sys; print(sys.version)'"` | Run the Pi's Python directly |
| `make debug [ARGS=...]` | Sync, start the app under debugpy on the Pi, wait for a debugger |
| `make debug-script ARGS="examples/gpio_check.py"` | Same, for any `.py` file in the project |
| `make deploy` | Sync to the Pi and prepare the virtualenv (no run) |
| `make run-remote [ARGS=...]` / `make simulate` | Run the already-deployed code on the Pi (no sync) |
| `make doctor` | Check tools, config, SSH, Pi Python, gpiozero, debugpy, sudo, service |
| `make test` / `make lint` / `make format` | Local pytest / ruff check + format check / auto-format |
| `make service-install` | Sync, install or update the systemd unit, enable at boot, restart |
| `make logs` / `make status` / `make restart` / `make stop` | Service management on the Pi |
| `./scripts/remote.sh ssh "<cmd>"` | Any shell command on the Pi |

### When does my code get copied to the Pi?

Saving a file does not sync anything by itself. Sync is part of the commands that need
fresh code:

| Command | Syncs first? | Then |
| --- | --- | --- |
| `make run`, `make blink` | yes | runs on the Pi in the foreground |
| `make debug`, `make debug-script` | yes | starts debugpy on the Pi |
| `make service-install` | yes | installs/restarts the service with the new code |
| `make deploy` | yes | only syncs and prepares the venv |
| `make run-remote`, `make simulate` | no | runs whatever was last synced |
| `make script`, `make python` | no | runs whatever was last synced |
| `make logs`, `status`, `restart`, `stop` | no | service management only |

rsync mirrors the project, so files you delete or rename on the laptop are removed on
the Pi too. Not copied: `.venv/`, `__pycache__/`, `.git/`, `.github/`, `.vscode/`,
`editors/`, `tests/`, caches, `deploy.conf`, `.env*`, `.DS_Store`. A service that is
already running keeps the old code until you run `make service-install` (or
`make deploy && make restart`).

If you want sync on every save, something like `fswatch -o src | xargs -n1 make deploy`
works on macOS (`brew install fswatch`); remember to restart the service as well.

## Configuration

Values can come from environment variables (`IOT_*`) or CLI flags; flags win.

| Env var | Flag | Default | Meaning |
| --- | --- | --- | --- |
| `IOT_LED_PIN` | `--led-pin` | `27` | BCM GPIO number for the LED |
| `IOT_INTERVAL` | `--interval` | `0.5` | seconds between LED toggles (or readings in threshold mode) |
| `IOT_BLINK` | `--blink` / `--no-blink` | `1` | blink each cycle; `--no-blink` makes the LED follow the temperature threshold |
| `IOT_THRESHOLD_C` | `--threshold` | `25.0` | threshold mode: LED on at or above this temperature (°C) |
| `IOT_SIMULATE` | `--simulate` / `--no-simulate` | `0` | use simulated hardware instead of GPIO |
| `IOT_DHT_PIN` | | `4` | BCM GPIO for the optional DHT22 data pin |

In blink mode the LED is on for `interval` seconds and off for `interval` seconds. Each
cycle logs one JSON line, for example:

```json
{"ts":"2026-12-21T09:00:00+00:00","host":"raspberrypi","pin":27,"led":true,"temperature_c":23.25,"threshold_c":25.0}
```

For the systemd service, edit the `Environment=` lines in `deploy/pi_app.service` and run
`make service-install`.

## Adding your own code

**Rename the demo (optional).** `pi_app` is just a placeholder name. To change it to
something else, say `greenshed`, run from the repo root:

```bash
git mv src/pi_app src/greenshed
git mv deploy/pi_app.service deploy/greenshed.service
git grep -l pi_app | xargs sed -i '' 's/pi_app/greenshed/g'   # macOS sed; drop '' on Linux
uv lock && make install && make test && make lint
make deploy
```

If you already installed the service under the old name, remove the old unit once:

```bash
./scripts/remote.sh ssh 'sudo systemctl disable --now pi_app; sudo rm -f /etc/systemd/system/pi_app.service; sudo systemctl daemon-reload'
```

**Your own hardware.** Keep GPIO code behind the `Hardware` protocol in
`src/pi_app/hardware.py`, with one simulated backend and one `gpiozero` backend. Then the
app still runs on your laptop and in tests:

```python
# src/pi_app/hardware.py
class Hardware(Protocol):
    def read_temperature(self) -> float: ...
    def set_led(self, on: bool) -> None: ...

    # def set_relay(self, on: bool) -> None: ...
```

A few things that make this easy to live with:

- Put `gpiozero` imports inside `GpioHardware.__init__`, not at module top level.
- Keep `SimulatedHardware` deterministic so tests stay simple.
- Add your logic to `read_once()` / `run()` in `src/pi_app/app.py`, and new settings to
  `Config` and `parse_args()`.
- Add tests in `tests/test_app.py` using a stub like `StubHardware`.
- Run `make test` on the laptop, then `make run` on the Pi.

**Python packages.**

- Laptop: `uv add <package>` (or add it under `dependencies` in `pyproject.toml`).
- Pi only: install into the user site of the Pi's Python, for example the DHT22 driver:

  ```bash
  ./scripts/remote.sh python -m pip install --user adafruit-circuitpython-dht
  ```

  Packages installed this way land in `~/.local` on the Pi and are visible from the
  project venv. Keep Pi-only packages out of the laptop runtime so tests stay portable.

## Debugging

`make debug` (or `make debug-script ARGS="examples/gpio_check.py"`) syncs, starts
`debugpy` on the Pi on `127.0.0.1:5678`, opens an SSH tunnel from `localhost:5678`, and
waits for a debugger to attach.

In VS Code, open the project folder on your laptop and run the **"Attach to Pi (pi_app)"**
launch configuration. VS Code support is optional: the templates live in
`editors/vscode/` (`tasks.json`, `extensions.json`), and `make deploy` copies them into a
git-ignored `.vscode/` folder and generates `launch.json` with the `pathMappings` for
your Pi. Breakpoints in local `src/` files bind to the Pi copies. The task list
(`Ctrl+Shift+B`) has deploy, run, start debug server, service install and local tests.

Any other DAP client works too: attach to `127.0.0.1:5678` and map the local project
root to the Pi project folder. If port 5678 is taken, use `DEBUG_PORT=5679 make debug`
and run `make deploy` so `launch.json` is rewritten to match.

## Running as a service

```bash
make service-install   # sync, install the unit, enable at boot, start/restart
make logs              # journalctl -u pi_app -f on the Pi
make status
make restart
make stop
```

The unit runs as your SSH user, restarts on failure, and points at `scripts/rpi/run.sh`
in the deployed project. Installing needs `sudo` on the Pi. To remove it:

```bash
./scripts/remote.sh ssh 'sudo systemctl disable --now pi_app && sudo rm /etc/systemd/system/pi_app.service && sudo systemctl daemon-reload'
```

## Wiring

**LED (default demo):** GPIO27 (physical pin 13) → 220–330 Ω resistor → LED anode (long
leg); LED cathode (short leg) → GND (physical pin 9). Any free pin works with
`--led-pin <BCM number>` or `IOT_LED_PIN`.

**DHT22 (optional):** data → GPIO4 (physical pin 7), VCC → 3.3 V, GND → GND, plus a
10 kΩ pull-up between data and 3.3 V. Without the sensor or its driver the app logs one
warning and uses a simulated temperature; the LED still runs on real GPIO.

## Checking that it runs on the Pi

- The log line has `"host"` (the Pi's hostname) and the startup line shows the
  interpreter, e.g. `python=/home/pi/pi_app/.venv/bin/python`. A Mac or Linux path there
  would mean it ran locally.
- `make python ARGS="-c 'import socket, sys; print(socket.gethostname(), sys.executable)'"`
  prints the Pi's hostname and interpreter.
- While `make run` is going: `./scripts/remote.sh ssh 'pgrep -af "[p]ython -m pi_app"'`
  shows the process on the Pi. `pgrep -fl pi_app` on the laptop shows nothing.
- Without `--simulate` the app cannot run on the laptop at all, because `gpiozero` is not
  installed there.
- On the Pi, `raspi-gpio get 27` alternates `level=1 func=OUTPUT` / `level=0 func=OUTPUT`
  while the LED blinks.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Set RPI_HOST in deploy.conf` | `cp deploy.conf.example deploy.conf` and fill it in |
| SSH asks for a password or says `Permission denied` | `ssh-copy-id pi@<host>`; check `RPI_HOST` / `RPI_PORT` |
| `Host key verification failed` | Run `ssh <user>@<host>` once and accept the fingerprint |
| `rsync: command not found` on the Pi | `sudo apt install -y rsync` on the Pi |
| `gpiozero is not installed` | `sudo apt install -y python3-gpiozero` on the Pi, or pass `--simulate` |
| `debugpy is not installed` during `make debug` | `./scripts/remote.sh python -m pip install --user debugpy` |
| `bind [127.0.0.1]:5678: Address already in use` | Another debug session is running, or use `DEBUG_PORT=5679 make debug` |
| `make service-install` asks for a password | Sudo on the Pi wants a password; run it where you can type it, or configure passwordless sudo for that user |
| LED does not blink | Check wiring and polarity, and that you used the BCM number (27), not the physical pin number; try `make script ARGS="examples/gpio_check.py 27"` |
| Logs say `DHT22 unavailable` | Expected without the sensor or driver; LED control still uses real GPIO |
| `ModuleNotFoundError: No module named 'pi_app'` on the Pi | Run through `scripts/rpi/run.sh` or `make run`, or set `PYTHONPATH=src` |
| Anything else | Run `make doctor` first; it checks each piece one by one |

## FAQ

**Do I need a Raspberry Pi to work on the code?**
No. `make test`, `make lint` and `make run-local` all run on simulated hardware on your
laptop. You only need the Pi for real GPIO.

**Do I need PyCharm, VS Code or any paid tool?**
No. Everything works from a terminal with `make` and `scripts/remote.sh`. VS Code is
supported if you want it, and `make deploy` sets it up for you.

**Does saving a file deploy it automatically?**
No. `make run`, `make debug` and `make service-install` sync before running. Use
`make deploy` to sync only, or a watcher if you want it on save.

**Will this work on other Raspberry Pi models or newer Raspberry Pi OS?**
Yes. Nothing in the project is model-specific; it only assumes SSH, `rsync`, `python3`
and `gpiozero`. I have run it on a Pi Zero 2 W, and the same steps apply to a Pi 3, 4, 5,
Zero or Compute Module (anything with the 40-pin GPIO header). Newer Raspberry Pi OS
releases ship newer Python (3.11, 3.13) and gpiozero 2.x; the code and tests support
those (CI runs Python 3.9, 3.12 and 3.14). Use `--led-pin` if you wire the LED to a
different pin.

**Why is there no `.vscode/` folder in the repo?**
The project is meant to be editor-agnostic. VS Code templates are in `editors/vscode/`,
and `make deploy` copies them into a git-ignored `.vscode/` together with a generated
`launch.json` that contains your Pi path. Deleting `.vscode/` is safe; the next deploy
recreates it.

## Project layout

```text
src/pi_app/
  __main__.py     `python -m pi_app` entry point
  app.py          Config, CLI, read_once(), run loop, JSON logging
  hardware.py     Hardware protocol, SimulatedHardware, GpioHardware (gpiozero)
tests/
  test_app.py     pytest suite with stub/simulated hardware
examples/
  gpio_check.py   prints Pi/Python/GPIO info and pulses GPIO27 once
scripts/
  deploy.sh       rsync to Pi + bootstrap + refresh local .vscode/
  remote.sh       laptop-side commands (run, script, python, debug, logs, service-install, ssh, ...)
  doctor.sh       read-only health check
  rpi/            scripts that run on the Pi:
    python.sh       runs the Pi's Python (venv if present, else system python3)
    run.sh          python.sh -m pi_app
    debug.sh        python.sh under debugpy
    bootstrap.sh    creates the venv, checks gpiozero
    install-service.sh  renders and installs the systemd unit
deploy/
  pi_app.service  systemd unit template
editors/vscode/
  tasks.json, extensions.json   optional VS Code templates
.vscode/                        generated by make deploy, git-ignored
.github/workflows/ci.yml        lint and tests on push/PR
deploy.conf.example             copy to deploy.conf and edit
llms.txt                        short project summary for LLM tools
Makefile
pyproject.toml, uv.lock
LICENSE                         MIT
```

## Notes from testing

I built this on a Mac (Apple Silicon, Python 3.14 via uv) for a Raspberry Pi Zero 2 W
running Raspbian 11 bullseye (Python 3.9.2, gpiozero 1.6.2, debugpy 1.8.21). There is
nothing model- or Python-version-specific in the code, so other Pi models and newer
Python 3 versions should behave the same; the tests pass on 3.9 and 3.14, and CI runs
3.9, 3.12 and 3.14. On that setup I verified:

- rsync deploy and running the app in the Pi's virtualenv, with logs arriving on the Mac.
- Real GPIO on GPIO27 blinking every 500 ms, checked on the Pi with `raspi-gpio get 27`
  (`level=1` / `level=0` alternating).
- A breakpoint hit inside `pi_app.app.read_once` on the Pi over a debugpy SSH tunnel,
  with the stack frame mapped back to the local path and a local variable evaluated.
  This was done with a small DAP protocol client, not by clicking through the VS Code UI.
- `make service-install` starting the systemd unit and logging readings. I removed the
  unit again after the test.

Not covered yet: real DHT22 sensor readings (the driver was never installed), Pi models
other than the Zero 2 W, Raspberry Pi OS bookworm/trixie (Python 3.11/3.13, gpiozero 2.x),
and Windows outside WSL.

If you publish your own version on GitHub, these topics fit:
`raspberry-pi`, `raspberry-pi-zero-2-w`, `iot`, `python`, `gpio`, `gpiozero`,
`remote-development`, `remote-interpreter`, `ssh`, `rsync`, `systemd`, `debugpy`,
`vs-code`, `boilerplate`, `template`, `raspbian`.

## License

[MIT](LICENSE) © 2026 Ujjal Dey
