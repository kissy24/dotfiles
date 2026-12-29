#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd -P -- "$SCRIPT_DIR" && pwd -P)

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [--help]

Remove links managed by mise. Remove the Windows .wslconfig when its deployment record matches.

  --help      Show this help
EOF
}

case "$#:${1:-}" in
    0:) ;;
    1:--help|1:-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

unset GITHUB_TOKEN GH_TOKEN
mise_binary=$(find_mise) || { echo "Error: Install standalone mise before running ./uninstall.sh." >&2; exit 1; }
check_mise_version "$mise_binary"

mise_dev_config=$(managed_mise_dev_config "$REPO_ROOT" "$HOME")
if [ -n "$mise_dev_config" ]; then
    set -- -E dev
fi
dotfiles_mise_config "$REPO_ROOT" "$REPO_ROOT/dotfiles.toml" '' "$@" dot unapply --yes
"$REPO_ROOT/scripts/install-wsl-config.sh" remove

echo "Uninstallation complete."
