"""Application: read the temperature periodically and switch an LED above a threshold."""

from __future__ import annotations

import argparse
import json
import logging
import os
import signal
import socket
import sys
import threading
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, replace
from datetime import datetime, timezone

from .hardware import GpioHardware, Hardware, SimulatedHardware

log = logging.getLogger("iotnode")

_TRUTHY = {"1", "true", "yes", "on"}


def _env_bool(env: Mapping[str, str], name: str, default: bool) -> bool:
    raw = env.get(name)
    if raw is None or raw == "":
        return default
    return raw.strip().lower() in _TRUTHY


@dataclass(frozen=True)
class Config:
    # Seconds between LED toggles (blink mode) or between temperature readings
    # (threshold mode, --no-blink).
    interval: float = 0.5
    threshold_c: float = 25.0
    simulate: bool = False
    led_pin: int = 27
    dht_pin: int = 4
    # Default mode: toggle the LED on/off every `interval` seconds (heartbeat /
    # wiring test). With --no-blink the LED follows the temperature threshold.
    blink: bool = True

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> Config:
        env = os.environ if env is None else env
        cfg = cls(
            interval=float(env.get("IOT_INTERVAL", "0.5")),
            threshold_c=float(env.get("IOT_THRESHOLD_C", "25.0")),
            simulate=_env_bool(env, "IOT_SIMULATE", False),
            led_pin=int(env.get("IOT_LED_PIN", "27")),
            dht_pin=int(env.get("IOT_DHT_PIN", "4")),
            blink=_env_bool(env, "IOT_BLINK", True),
        )
        cfg.validate()
        return cfg

    def validate(self) -> None:
        if self.interval <= 0:
            raise ValueError(f"interval must be > 0, got {self.interval}")
        if not 0 < self.led_pin <= 27:
            raise ValueError(f"led_pin must be a BCM GPIO number (1-27), got {self.led_pin}")
        if not 0 < self.dht_pin <= 27:
            raise ValueError(f"dht_pin must be a BCM GPIO number (1-27), got {self.dht_pin}")


@dataclass(frozen=True)
class Args:
    simulate: bool | None
    interval: float | None
    threshold_c: float | None
    blink: bool | None
    led_pin: int | None
    once: bool


def parse_args(argv: Sequence[str] | None) -> Args:
    parser = argparse.ArgumentParser(
        prog="iotnode",
        description="Blink an LED on a Raspberry Pi GPIO pin (and log each change as JSON).",
    )
    parser.add_argument(
        "--simulate",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="use simulated hardware instead of GPIO (env: IOT_SIMULATE)",
    )
    parser.add_argument(
        "--interval",
        type=float,
        default=None,
        help="seconds between LED toggles / readings, > 0 (env: IOT_INTERVAL, default 0.5)",
    )
    parser.add_argument(
        "--led-pin",
        type=int,
        default=None,
        help="BCM GPIO number for the LED (env: IOT_LED_PIN, default 27)",
    )
    parser.add_argument(
        "--blink",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="blink the LED on/off each cycle (default); --no-blink follows the temperature "
        "threshold instead (env: IOT_BLINK, default 1)",
    )
    parser.add_argument(
        "--threshold",
        type=float,
        default=None,
        help="with --no-blink: LED turns on at/above this temperature in C "
        "(env: IOT_THRESHOLD_C, default 25.0)",
    )
    parser.add_argument("--once", action="store_true", help="do one cycle, print it, exit")
    ns = parser.parse_args(argv)
    return Args(
        simulate=ns.simulate,
        interval=ns.interval,
        threshold_c=ns.threshold,
        blink=ns.blink,
        led_pin=ns.led_pin,
        once=ns.once,
    )


def resolve_config(args: Args, env: Mapping[str, str] | None = None) -> Config:
    """Environment first, then non-None CLI flags override it."""
    cfg = Config.from_env(env)
    overrides = {}
    if args.simulate is not None:
        overrides["simulate"] = args.simulate
    if args.interval is not None:
        overrides["interval"] = args.interval
    if args.threshold_c is not None:
        overrides["threshold_c"] = args.threshold_c
    if args.blink is not None:
        overrides["blink"] = args.blink
    if args.led_pin is not None:
        overrides["led_pin"] = args.led_pin
    cfg = replace(cfg, **overrides)
    cfg.validate()
    return cfg


def build_hardware(config: Config) -> Hardware:
    if config.simulate:
        return SimulatedHardware()
    try:
        return GpioHardware(led_pin=config.led_pin, dht_pin=config.dht_pin)
    except ImportError as exc:
        raise RuntimeError(
            "gpiozero is not installed. On the Pi run 'sudo apt install python3-gpiozero', "
            "or pass --simulate to run without hardware."
        ) from exc


def read_once(hardware: Hardware, config: Config, *, led: bool | None = None) -> dict[str, object]:
    """Take one reading. `led` forces the LED state; by default it follows the threshold."""
    temperature = hardware.read_temperature()
    led_on = temperature >= config.threshold_c if led is None else led
    hardware.set_led(led_on)
    return {
        "ts": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        # Hostname of the machine that really ran this cycle (the Pi, not your dev box).
        "host": socket.gethostname(),
        "pin": config.led_pin,
        "led": led_on,
        "temperature_c": round(temperature, 2),
        "threshold_c": config.threshold_c,
    }


def run(hardware: Hardware, config: Config, stop: threading.Event) -> None:
    log.info(
        "starting on %s: python=%s pid=%s mode=%s pin=GPIO%s interval=%ss threshold=%sC",
        socket.gethostname(),
        sys.executable,
        os.getpid(),
        "blink" if config.blink else "threshold",
        config.led_pin,
        config.interval,
        config.threshold_c,
    )
    led_on = False
    while not stop.is_set():
        if config.blink:
            led_on = not led_on
            reading = read_once(hardware, config, led=led_on)
        else:
            reading = read_once(hardware, config)
        log.info("%s", json.dumps(reading, separators=(",", ":")))
        stop.wait(config.interval)
    log.info("stopped")


def cli(argv: Sequence[str] | None = None) -> int:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    args = parse_args(argv)
    try:
        config = resolve_config(args)
    except ValueError as exc:
        log.error("invalid configuration: %s", exc)
        return 2

    try:
        hardware = build_hardware(config)
    except RuntimeError as exc:
        log.error("%s", exc)
        return 1

    stop = threading.Event()

    def _request_stop(signum: int, _frame: object) -> None:
        log.info("received signal %s, shutting down", signum)
        stop.set()

    signal.signal(signal.SIGINT, _request_stop)
    signal.signal(signal.SIGTERM, _request_stop)

    try:
        if args.once:
            forced = True if config.blink else None
            reading = read_once(hardware, config, led=forced)
            log.info("%s", json.dumps(reading, separators=(",", ":")))
        else:
            run(hardware, config, stop)
    finally:
        hardware.close()
    return 0


def main() -> None:
    sys.exit(cli())


if __name__ == "__main__":
    main()
