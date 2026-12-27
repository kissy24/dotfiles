#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd -P -- "$SCRIPT_DIR" && pwd -P)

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
# Older setups recorded the logical checkout path in their symlinks.
if logical_repo_root=$(cd -L -- "$SCRIPT_DIR" 2>/dev/null && pwd -L) &&
    [ "$logical_repo_root" != "$REPO_ROOT" ] && [ "$logical_repo_root" -ef "$REPO_ROOT" ]; then
    remove_symlinks "$logical_repo_root" "$HOME"
fi
"$REPO_ROOT/scripts/install-wsl-config.sh" remove

echo "Uninstallation complete."
