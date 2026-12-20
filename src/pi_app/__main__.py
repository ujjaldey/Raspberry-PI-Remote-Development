"""Allow `python -m pi_app` on the Pi (where the project is not pip-installed)."""

import sys

from .app import cli

if __name__ == "__main__":
    sys.exit(cli())
