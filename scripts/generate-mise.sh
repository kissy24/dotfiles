#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd -P -- "$(dirname "$0")/.." && pwd -P)

case "$#:${1:-}" in
    1:dotfiles)
        # shellcheck source=scripts/lib/dotfiles.sh
        source "$REPO_ROOT/scripts/lib/dotfiles.sh"
        printf '%s\n' '# Regenerate with: bash scripts/generate-mise.sh dotfiles > dotfiles.toml' '[dotfiles]'
        managed_dotfile_links | while IFS=' ' read -r destination source_path; do
            case "$destination" in
                .config/mise/*) continue ;;
            esac
            printf '"~/%s" = "%s"\n' "$destination" "$source_path"
        done
        ;;
    1:apt)
        printf '%s\n' '# Regenerate with: bash scripts/generate-mise.sh apt > packages/apt.toml' '[bootstrap.packages]'
        while IFS= read -r package || [ -n "$package" ]; do
            [[ $package =~ ^[[:space:]]*$ || $package =~ ^[[:space:]]*'#' ]] && continue
            printf '"apt:%s" = "latest"\n' "$package"
        done < "$REPO_ROOT/packages/apt.txt"
        ;;
    *)
        echo "Usage: bash scripts/generate-mise.sh {dotfiles|apt}" >&2
        exit 2
        ;;
esac
