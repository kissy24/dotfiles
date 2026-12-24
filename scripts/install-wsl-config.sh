#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
SOURCE_CONFIG="$REPO_ROOT/config/wsl/.wslconfig"
ACTION=${1:-0}

if [ "${DOTFILES_TEST_WSL:-0}" != 1 ]; then
    if ! grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
        exit 0
    fi
    if ! command -v powershell.exe >/dev/null 2>&1 || ! command -v wslpath >/dev/null 2>&1; then
        echo "- Skipping Windows .wslconfig: Windows interop is unavailable"
        exit 0
    fi
fi

if [ -n "${WSL_CONFIG_DEST:-}" ]; then
    dest=$WSL_CONFIG_DEST
else
    windows_profile=$(powershell.exe -NoProfile -NonInteractive -Command \
        '[Environment]::GetFolderPath("UserProfile")' | tr -d '\r')
    dest=$(wslpath -u "${windows_profile}\\.wslconfig")
fi

exec python3 "$REPO_ROOT/scripts/wsl_config.py" "$ACTION" "$SOURCE_CONFIG" "$dest"
