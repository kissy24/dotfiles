#!/bin/bash
set -euo pipefail
REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"
force=0
case "$#:${1:-}" in
    0:) ;;
    1:--force) force=1 ;;
    1:--migrate-config) python3 -I "$REPO_ROOT/scripts/migrate-config.py" "$REPO_ROOT" "$HOME" ;;
    *) echo "Usage: ./scripts/deploy-config.sh [--force | --migrate-config]" >&2; exit 2 ;;
esac
deploy_dotfiles "$REPO_ROOT" "$HOME" "$force"
