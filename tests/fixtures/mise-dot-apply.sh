#!/bin/bash
set -euo pipefail

# This fixture only creates known dotfile links. The real command runs after setup.
test "$#" -eq 3
test "$1 $2" = 'dot apply'
test "$PWD" = /
test "$MISE_CONFIG_DIR" = /dev/null
test "$MISE_SYSTEM_CONFIG_DIR" = /dev/null
test "$MISE_SYSTEM_CONFIG_FILE" = /dev/null/config.toml
test "$MISE_GLOBAL_CONFIG_FILE" -ef "$DOTFILES_TEST_CHECKOUT/dotfiles.toml"

while read -r dest source_file; do
    [ "$3" = "$HOME/$dest" ] || continue
    test "$dest" != .config/mise/config.toml
    test -e "$DOTFILES_TEST_CHECKOUT/$source_file"
    if [ "$dest" = .zshrc ]; then
        case "${DOTFILES_TEST_DOT_RESULT:-}" in
            failure) exit 48 ;;
            no-link) exit 0 ;;
            unexpected-link) source_file=config/zsh/.zshenv ;;
        esac
    fi
    mkdir -p "$(dirname "$3")"
    ln -s "$DOTFILES_TEST_CHECKOUT/$source_file" "$3"
    if [ "$dest" = .zshrc ] && [ "${DOTFILES_TEST_DOT_RESULT:-}" = failure-after-link ]; then
        exit 48
    fi
    exit 0
done < "$DOTFILES_TEST_LINKS"

printf 'Unexpected dotfile target: %s\n' "$3" >&2
exit 99
