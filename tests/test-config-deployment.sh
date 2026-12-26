#!/bin/bash
set -euo pipefail
REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/config-deployment-test.XXXXXX")
trap 'rm -rf "$TMP_ROOT"' EXIT
TMP_ROOT=$(cd "$TMP_ROOT" && pwd)
fixture_repo="$TMP_ROOT/repo"
target_home="$TMP_ROOT/home"
codex_home="$TMP_ROOT/codex-home"
export XDG_DATA_HOME="$TMP_ROOT/data"
export CODEX_HOME="$codex_home"
# Snapshot migration fixtures use the default configuration paths.
unset XDG_CONFIG_HOME
mkdir -p "$fixture_repo/scripts/lib" "$target_home" "$codex_home"
cp "$REPO_ROOT/scripts/"{deploy-config.sh,migrate-config.py} "$fixture_repo/scripts/"
cp "$REPO_ROOT/scripts/lib/dotfiles.sh" "$fixture_repo/scripts/lib/"
printf 'personal config\n' > "$codex_home/config.toml"
legacy_codex_link="$fixture_repo/codex/AGENTS.md"
ln -s "$legacy_codex_link" "$codex_home/AGENTS.md"

deploy_config() {
    HOME="$target_home" "$fixture_repo/scripts/deploy-config.sh" "$@" >/dev/null
}

assert_codex_unchanged() {
    test ! -L "$codex_home/config.toml"
    grep -qx 'personal config' "$codex_home/config.toml"
    test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
    test -z "$(find "$codex_home" -mindepth 1 -maxdepth 1 ! -name config.toml ! -name AGENTS.md -print)"
}

while read -r dest source; do
    mkdir -p "$(dirname "$fixture_repo/$source")"
    if [ "$dest" = .config/nvim ]; then
        mkdir -p "$fixture_repo/$source"
        printf 'trusted\n' > "$fixture_repo/$source/config.txt"
    else
        printf 'trusted\n' > "$fixture_repo/$source"
    fi
done < "$REPO_ROOT/tests/fixtures/dotfile-links.txt"
# Revert links made with the old snapshot layout, preserving the old release and link backups.
snapshot="$XDG_DATA_HOME/dotfiles/releases/previous"
mkdir -p "$snapshot"
ln -s "$snapshot" "$XDG_DATA_HOME/dotfiles/current"
while read -r dest source; do
    mkdir -p "$(dirname "$snapshot/$dest")" "$(dirname "$target_home/$dest")"
    if [ -d "$fixture_repo/$source" ]; then
        cp -R "$fixture_repo/$source" "$snapshot/$dest"
    else
        cp "$fixture_repo/$source" "$snapshot/$dest"
    fi
    if [ "$dest" = .config/lazygit/config.yml ]; then
        dest=.config/lazygit
    fi
    ln -s "$XDG_DATA_HOME/dotfiles/current/$dest" "$target_home/$dest"
done < "$REPO_ROOT/tests/fixtures/dotfile-links.txt"
deploy_config
while read -r dest source; do
    test "$(readlink "$target_home/$dest")" = "$fixture_repo/$source"
done < "$REPO_ROOT/tests/fixtures/dotfile-links.txt"
assert_codex_unchanged
test "$(readlink "$target_home"/.zshrc.backup-*/original)" = "$XDG_DATA_HOME/dotfiles/current/.zshrc"
test "$(readlink "$XDG_DATA_HOME/dotfiles/current")" = "$snapshot"
grep -qx trusted "$snapshot/.zshrc"
# Checkout edits, including local config, are visible without deploying again.
printf 'edited\n' > "$fixture_repo/config/zsh/.zshrc"
printf 'local value\n' > "$fixture_repo/config/nvim/local.txt"
grep -qx edited "$target_home/.zshrc"
grep -qx 'local value' "$target_home/.config/nvim/local.txt"
grep -qx trusted "$snapshot/.zshrc"
# Repeated deployment creates neither snapshots nor extra backups.
before=$(find "$target_home" -name '*.backup-*' -print | sort)
deploy_config
test "$before" = "$(find "$target_home" -name '*.backup-*' -print | sort)"
test "$(find "$XDG_DATA_HOME/dotfiles/releases" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" = 1
# Unrelated files and links remain untouched, even at a managed leaf.
rm "$target_home/.zshrc" "$target_home/.zshenv"
printf 'local config\n' > "$target_home/.zshrc"
ln -s missing-relative-target "$target_home/.zshenv"
deploy_config
grep -qx 'local config' "$target_home/.zshrc"
test "$(readlink "$target_home/.zshenv")" = missing-relative-target
remove_symlinks "$fixture_repo" "$target_home" >/dev/null
test ! -L "$target_home/.config/nvim"
test "$(readlink "$target_home/.zshenv")" = missing-relative-target
grep -qx 'local config' "$target_home/.zshrc"
grep -qx edited "$fixture_repo/config/zsh/.zshrc"
grep -qx trusted "$snapshot/.zshrc"

deploy_config --force
test "$(readlink "$target_home/.zshrc")" = "$fixture_repo/config/zsh/.zshrc"
assert_codex_unchanged

# Ordinary deployment does not create a default Codex home.
target_home="$TMP_ROOT/default-home"
mkdir -p "$target_home"
unset CODEX_HOME
deploy_config
test ! -e "$target_home/.codex"
test ! -L "$target_home/.codex"
deploy_config --force
test ! -e "$target_home/.codex"
test ! -L "$target_home/.codex"

# mise alone follows a custom XDG configuration path.
target_home="$TMP_ROOT/xdg-home"
export XDG_CONFIG_HOME="$TMP_ROOT/xdg-config"
mkdir -p "$target_home" "$XDG_CONFIG_HOME/mise"
printf 'personal mise config\n' > "$XDG_CONFIG_HOME/mise/config.toml"
deploy_config
test ! -L "$XDG_CONFIG_HOME/mise/config.toml"
grep -qx 'personal mise config' "$XDG_CONFIG_HOME/mise/config.toml"
test ! -e "$target_home/.config/mise"
test "$target_home/.config/nvim" -ef "$fixture_repo/config/nvim"
deploy_config --force
test "$XDG_CONFIG_HOME/mise/config.toml" -ef "$fixture_repo/config/mise/config.toml"
grep -qx 'personal mise config' "$XDG_CONFIG_HOME/mise"/config.toml.backup-*/original
remove_symlinks "$fixture_repo" "$target_home" >/dev/null
test ! -L "$XDG_CONFIG_HOME/mise/config.toml"
grep -qx 'personal mise config' "$XDG_CONFIG_HOME/mise"/config.toml.backup-*/original

echo 'Direct configuration links reflect checkout edits and preserve previous snapshots.'
