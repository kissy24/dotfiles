#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd "$SCRIPT_DIR" && pwd)

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [--help]

Remove managed symlinks and the Windows .wslconfig when its deployment record matches.

  --help      Show this help
EOF
}

case "$#:${1:-}" in
    0:) ;;
    1:--help|1:-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

remove_symlinks "${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/current" "$HOME"
remove_symlinks "$REPO_ROOT" "$HOME"
"$REPO_ROOT/scripts/install-wsl-config.sh" remove

echo "Uninstallation complete."
