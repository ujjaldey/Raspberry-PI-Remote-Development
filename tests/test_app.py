"""Tests that run on macOS (and in CI) using fake/simulated hardware."""

from __future__ import annotations

import json
import logging
import socket
import threading

import pytest

from iotnode.app import Config, cli, parse_args, read_once, resolve_config, run
from iotnode.hardware import SimulatedHardware


class StubHardware:
    def __init__(self, temperatures: list[float]) -> None:
        self._temperatures = list(temperatures)
        self.led_states: list[bool] = []
        self.closed = False

    def read_temperature(self) -> float:
        return self._temperatures.pop(0)

    def set_led(self, on: bool) -> None:
        self.led_states.append(on)

    def close(self) -> None:
        self.closed = True


def test_simulated_hardware_stays_in_range_and_crosses_threshold() -> None:
    hw = SimulatedHardware()
    readings = [hw.read_temperature() for _ in range(60)]
    assert min(readings) >= SimulatedHardware.LOW_C
    assert max(readings) <= SimulatedHardware.HIGH_C
    assert min(readings) < 25.0 < max(readings)


def test_read_once_turns_led_on_at_or_above_threshold() -> None:
    hw = StubHardware([24.9, 25.0, 30.0])
    cfg = Config(threshold_c=25.0)

    cold = read_once(hw, cfg)
    edge = read_once(hw, cfg)
    hot = read_once(hw, cfg)

    assert cold["led"] is False
    assert edge["led"] is True
    assert hot["led"] is True
    assert hot["pin"] == 27
    assert hw.led_states == [False, True, True]
    assert hot["temperature_c"] == 30.0
    assert hot["threshold_c"] == 25.0
    assert hot["ts"].endswith("+00:00")
    assert hot["host"] == socket.gethostname()


def test_from_env_defaults() -> None:
    # Default behaviour: blink on BCM GPIO27 every 500 ms.
    cfg = Config.from_env({})
    assert cfg == Config(
        interval=0.5,
        threshold_c=25.0,
        simulate=False,
        led_pin=27,
        dht_pin=4,
        blink=True,
    )


def test_from_env_parses_values() -> None:
    cfg = Config.from_env(
        {
            "IOT_INTERVAL": "1.5",
            "IOT_THRESHOLD_C": "21",
            "IOT_SIMULATE": "YES",
            "IOT_LED_PIN": "5",
            "IOT_DHT_PIN": "6",
            "IOT_BLINK": "0",
        }
    )
    assert cfg.interval == 1.5
    assert cfg.threshold_c == 21.0
    assert cfg.simulate is True
    assert cfg.led_pin == 5
    assert cfg.dht_pin == 6
    assert cfg.blink is False


def test_from_env_rejects_bad_values() -> None:
    with pytest.raises(ValueError):
        Config.from_env({"IOT_INTERVAL": "0"})
    with pytest.raises(ValueError):
        Config.from_env({"IOT_LED_PIN": "99"})
    with pytest.raises(ValueError):
        Config.from_env({"IOT_INTERVAL": "abc"})


def test_cli_flags_override_env() -> None:
    args = parse_args(["--threshold", "22.5", "--led-pin", "5", "--no-blink"])
    cfg = resolve_config(
        args,
        {"IOT_THRESHOLD_C": "30", "IOT_INTERVAL": "5", "IOT_LED_PIN": "27", "IOT_BLINK": "1"},
    )
    assert cfg.threshold_c == 22.5
    assert cfg.interval == 5.0
    assert cfg.led_pin == 5
    assert cfg.blink is False


def test_blink_mode_alternates_led_every_cycle(caplog: pytest.LogCaptureFixture) -> None:
    hw = StubHardware([24.0, 24.0, 24.0, 24.0])  # below threshold: blink must ignore temp
    cfg = Config(interval=0.01, threshold_c=25.0, simulate=True)  # blink=True and pin 27 default
    assert cfg.blink is True
    assert cfg.led_pin == 27
    stop = threading.Event()
    call_count = 0
    original = hw.read_temperature

    def read_and_stop() -> float:
        nonlocal call_count
        call_count += 1
        if call_count == 4:
            stop.set()
        return original()

    hw.read_temperature = read_and_stop  # type: ignore[method-assign]

    with caplog.at_level(logging.INFO, logger="iotnode"):
        run(hw, cfg, stop)

    payloads = [
        json.loads(r.getMessage()) for r in caplog.records if r.getMessage().startswith("{")
    ]
    assert [p["led"] for p in payloads] == [True, False, True, False]
    assert hw.led_states == [True, False, True, False]
    assert {p["pin"] for p in payloads} == {27}


def test_run_loop_logs_json_and_stops(caplog: pytest.LogCaptureFixture) -> None:
    hw = StubHardware([24.0, 26.0])
    cfg = Config(interval=0.01, threshold_c=25.0, simulate=True, blink=False)
    stop = threading.Event()
    call_count = 0
    original = hw.read_temperature

    def read_and_stop() -> float:
        nonlocal call_count
        call_count += 1
        if call_count == 2:
            stop.set()
        return original()

    hw.read_temperature = read_and_stop  # type: ignore[method-assign]

    with caplog.at_level(logging.INFO, logger="iotnode"):
        run(hw, cfg, stop)

    payloads = [
        json.loads(r.getMessage()) for r in caplog.records if r.getMessage().startswith("{")
    ]
    assert [p["led"] for p in payloads] == [False, True]
    assert hw.led_states == [False, True]


def test_cli_once_simulated(caplog: pytest.LogCaptureFixture) -> None:
    with caplog.at_level(logging.INFO, logger="iotnode"):
        assert cli(["--simulate", "--once", "--no-blink", "--threshold", "22"]) == 0
    payloads = [
        json.loads(r.getMessage()) for r in caplog.records if r.getMessage().startswith("{")
    ]
    assert len(payloads) == 1
    assert payloads[0]["led"] is True
    assert payloads[0]["threshold_c"] == 22.0
    assert payloads[0]["pin"] == 27


def test_cli_rejects_invalid_interval() -> None:
    assert cli(["--simulate", "--once", "--interval", "0"]) == 2
