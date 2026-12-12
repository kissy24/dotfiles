#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd "$SCRIPT_DIR" && pwd)
CODEX_ONLY=0

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [--codex-only]

Remove managed symlinks and the Windows .wslconfig when its deployment record matches.

  --codex-only Remove only Codex configuration links
  --help      Show this help
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --codex-only) CODEX_ONLY=1; shift ;;
        --help|-h) usage; exit 0 ;;
        *) echo "Error: Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [ "$CODEX_ONLY" -eq 1 ]; then
    remove_symlinks "$REPO_ROOT/codex" "${CODEX_HOME:-$HOME/.codex}" managed_codex_paths
    echo "Codex-only uninstall complete."
    exit 0
fi

remove_symlinks "${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/current" "$HOME"
remove_symlinks "$REPO_ROOT" "$HOME"
remove_symlinks "$REPO_ROOT/codex" "${CODEX_HOME:-$HOME/.codex}" managed_codex_paths
"$REPO_ROOT/scripts/install-wsl-config.sh" remove

echo "Uninstallation complete."
