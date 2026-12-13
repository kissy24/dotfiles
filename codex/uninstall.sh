#!/bin/bash
set -eu
directory=$(CDPATH="" cd -- "$(dirname "$0")" && pwd -L)
exec python3 -I "$directory/links.py" uninstall "$@"
