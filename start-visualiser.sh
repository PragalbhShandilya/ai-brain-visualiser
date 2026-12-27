#!/bin/sh
# Source preview: only an existing Python, no installs or browser launch.
set -eu
cd "$(dirname "$0")"
if ! command -v python3 >/dev/null 2>&1; then
  printf '%s\n' 'An existing Python 3.9+ installation is required; nothing was downloaded.' >&2
  exit 2
fi
exec python3 -I -B portable_app.py "$@"
