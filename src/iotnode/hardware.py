"""Hardware access, split into simulated and real (Raspberry Pi GPIO) backends.

Only `GpioHardware` touches the Pi-specific libraries, and it imports them lazily,
so everything else can be imported, run and tested on macOS.
"""

from __future__ import annotations

import logging
from typing import Protocol

log = logging.getLogger("iotnode.hardware")


class Hardware(Protocol):
    """What the application needs from the physical world."""

    def read_temperature(self) -> float: ...

    def set_led(self, on: bool) -> None: ...

    def close(self) -> None: ...


class SimulatedHardware:
    """In-memory stand-in: temperature ramps up and down across the LED threshold."""

    LOW_C = 23.0
    HIGH_C = 26.0
    STEP_C = 0.25

    def __init__(self) -> None:
        self._temperature = self.LOW_C
        self._rising = True
        self.led_on = False

    def read_temperature(self) -> float:
        self._temperature += self.STEP_C if self._rising else -self.STEP_C
        if self._temperature >= self.HIGH_C:
            self._rising = False
        elif self._temperature <= self.LOW_C:
            self._rising = True
        return round(self._temperature, 2)

    def set_led(self, on: bool) -> None:
        self.led_on = on

    def close(self) -> None:
        self.led_on = False


class GpioHardware:
    """Real hardware: LED on `led_pin` (default BCM 27), optional DHT22 sensor on `dht_pin`.

    gpiozero ships with Raspberry Pi OS (or `sudo apt install python3-gpiozero`).
    The DHT22 driver (`pip install adafruit-circuitpython-dht`) is optional; if it or
    the sensor is missing, temperature readings fall back to a simulated value so the
    rest of the node (LED, deployment, systemd service) still works.
    """

    def __init__(self, led_pin: int = 27, dht_pin: int = 4) -> None:
        from gpiozero import LED  # lazy: not installed on macOS

        self._led = LED(led_pin)
        self._dht = None
        self._fallback = SimulatedHardware()

        try:
            import adafruit_dht
            import board

            pin = getattr(board, f"D{dht_pin}")
            self._dht = adafruit_dht.DHT22(pin, use_pulseio=False)
        except Exception as exc:  # ImportError, missing libgpiod, bad pin, ...
            log.warning("DHT22 unavailable (%s); using simulated temperature", exc)

    def read_temperature(self) -> float:
        if self._dht is None:
            return self._fallback.read_temperature()
        try:
            value = self._dht.temperature
            if value is None:
                raise RuntimeError("sensor returned no reading yet")
            return float(value)
        except RuntimeError as exc:
            # DHT22 reads fail routinely; the next cycle usually succeeds.
            log.warning("DHT22 read failed (%s); using simulated temperature", exc)
            return self._fallback.read_temperature()

    def set_led(self, on: bool) -> None:
        if on:
            self._led.on()
        else:
            self._led.off()

    def close(self) -> None:
        self._led.close()
        if self._dht is not None:
            self._dht.exit()
