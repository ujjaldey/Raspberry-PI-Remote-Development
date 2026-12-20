UV ?= uv
SHELL := /bin/bash

.DEFAULT_GOAL := help
.PHONY: help install doctor test lint format run blink run-local run-remote simulate script python debug debug-script deploy logs status restart stop service-install

help: ## List available targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

install: ## Create/refresh the local dev environment (macOS/Linux)
	$(UV) sync --extra dev

doctor: ## Check local tools, deploy.conf, SSH access and the Pi's Python/GPIO setup
	./scripts/doctor.sh

test: ## Run the test suite locally (no hardware needed)
	$(UV) run pytest -q

lint: ## Check formatting and lint rules
	$(UV) run ruff check . && $(UV) run ruff format --check .

format: ## Auto-format the code
	$(UV) run ruff format . && $(UV) run ruff check --fix .

run: ## Sync to the Pi and run there: blinks LED on GPIO27 every 500 ms, logs to this console
	./scripts/deploy.sh
	./scripts/remote.sh run $(ARGS)

blink: ## Same as `run` in blink mode (ARGS="--interval 1 --led-pin 17")
	./scripts/deploy.sh
	./scripts/remote.sh run --blink $(ARGS)

run-local: ## Run on the Mac with the Mac's Python (simulated LED, no GPIO)
	$(UV) run iotnode --simulate

run-remote: ## Run the already-deployed code on the Pi (no sync)
	./scripts/remote.sh run $(ARGS)

simulate: ## Run the app on the Pi in simulation mode (no GPIO access needed)
	./scripts/remote.sh simulate

python: ## Run the Pi's Python directly, e.g. make python ARGS="--version"
	./scripts/remote.sh python $(ARGS)

script: ## Run a project .py file on the Pi, e.g. make script ARGS="examples/blink.py"
	./scripts/remote.sh script $(ARGS)

debug: ## Sync, start the app under debugpy on the Pi, wait for "Attach to Pi"
	./scripts/deploy.sh
	./scripts/remote.sh debug $(ARGS)

debug-script: ## Same as `debug`, for a .py file in this project (ARGS="path.py --flag")
	./scripts/deploy.sh
	./scripts/remote.sh debug-script $(ARGS)

deploy: ## Sync code to the Pi over SSH and prepare its virtualenv
	./scripts/deploy.sh

logs: ## Follow the systemd service logs on the Pi
	./scripts/remote.sh logs

status: ## Show systemd service status on the Pi
	./scripts/remote.sh status

restart: ## Restart the systemd service on the Pi
	./scripts/remote.sh restart

stop: ## Stop the systemd service on the Pi
	./scripts/remote.sh stop

service-install: ## Sync to the Pi, then install/update the systemd unit and (re)start it
	./scripts/deploy.sh
	./scripts/remote.sh service-install
