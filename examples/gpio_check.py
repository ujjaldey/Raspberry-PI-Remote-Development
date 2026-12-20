"""Verify the Pi's Python + GPIO stack. Runs on the Pi via the remote interpreter.

make script ARGS="examples/gpio_check.py"
make script ARGS="examples/gpio_check.py 27"        # choose the LED GPIO (default 27)
make debug-script ARGS="examples/gpio_check.py"     # same, under debugpy
"""

from __future__ import annotations

import platform
import sys
import time

from gpiozero import LED, Device


def main() -> None:
    led_pin = int(sys.argv[1]) if len(sys.argv) > 1 else 27

    print("python:  ", sys.version.split()[0], "at", sys.executable)
    print("host:    ", platform.node(), platform.machine())

    with LED(led_pin) as led:
        print("pin factory:", type(Device.pin_factory).__name__)
        print(f"GPIO{led_pin}: on")
        led.on()
        time.sleep(0.5)
        led.off()
        print(f"GPIO{led_pin}: off")

    print("GPIO check OK")


if __name__ == "__main__":
    main()
