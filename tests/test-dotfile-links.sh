#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dotfile-links-test.XXXXXX")
trap 'rm -rf "$TMP_ROOT"' EXIT
trap 'printf "Dotfile link assertion failed at line %s.\n" "$LINENO" >&2' ERR
# Exercise the default configuration paths under each fixture home.
unset XDG_CONFIG_HOME

fixture_repo="$TMP_ROOT/repo"
target_home="$TMP_ROOT/home"
expected_links="$REPO_ROOT/tests/fixtures/dotfile-links.txt"
while read -r dest source; do
    mkdir -p "$(dirname "$fixture_repo/$source")"
    if [ "$dest" = .config/nvim ]; then
        mkdir -p "$fixture_repo/$source"
        printf 'managed\n' > "$fixture_repo/$source/init.lua"
    else
        printf 'managed\n' > "$fixture_repo/$source"
    fi
done < "$expected_links"

mkdir -p "$target_home/.config/nvim" "$target_home/.config/gh"
mkdir -p "$target_home/.config/rio" "$target_home/.config/lazygit"
printf 'local rio config\n' > "$target_home/.config/rio/config.toml"
printf 'local theme\n' > "$target_home/.config/rio/theme.toml"
printf 'local lazygit state\n' > "$target_home/.config/lazygit/state.yml"
printf 'original shell\n' > "$target_home/.zshrc"
printf 'original editor\n' > "$target_home/.config/nvim/init.lua"
printf 'local gh config\n' > "$target_home/.config/gh/config.yml"
printf 'local auth sentinel\n' > "$target_home/.config/gh/hosts.yml"
chmod 600 "$target_home/.config/gh/hosts.yml"
ln -s missing-relative-target "$target_home/.zshenv"
# Retired configurations are unmanaged, even when linked to this repository.
ln -s "$fixture_repo/.tmux.conf" "$target_home/.tmux.conf"
ln -s "$fixture_repo/.config/sheldon" "$target_home/.config/sheldon"

create_symlinks "$fixture_repo" "$target_home" 0 >/dev/null
test "$target_home/.local/bin/pkgupd" -ef "$fixture_repo/bin/pkgupd"
grep -qx 'local rio config' "$target_home/.config/rio/config.toml"
test ! -L "$target_home/.zshrc"
grep -qx 'original shell' "$target_home/.zshrc"
grep -qx 'original editor' "$target_home/.config/nvim/init.lua"
grep -qx 'local gh config' "$target_home/.config/gh/config.yml"
test "$(readlink "$target_home/.zshenv")" = missing-relative-target
test -z "$(find "$target_home" -name '*.backup-*' -print)"
test "$(readlink "$target_home/.tmux.conf")" = "$fixture_repo/.tmux.conf"

create_symlinks "$fixture_repo" "$target_home" 1 >/dev/null
grep -qx 'original shell' "$target_home"/.zshrc.backup-*/original
grep -qx 'original editor' "$target_home"/.config/nvim.backup-*/original/init.lua
grep -qx 'local gh config' "$target_home"/.config/gh/config.yml.backup-*/original
test "$(readlink "$target_home"/.zshenv.backup-*/original)" = missing-relative-target
grep -qx 'local rio config' "$target_home"/.config/rio/config.toml.backup-*/original
while read -r dest source; do
    test "$(readlink "$target_home/$dest")" = "$fixture_repo/$source"
done < "$expected_links"
test ! -L "$target_home/.config/gh"
test ! -L "$target_home/.config/lazygit"
grep -qx 'local lazygit state' "$target_home/.config/lazygit/state.yml"
grep -qx 'local auth sentinel' "$target_home/.config/gh/hosts.yml"
test -n "$(find "$target_home/.config/gh/hosts.yml" -perm 600 -print)"

# Repeated setup must not back up links that are already managed.
before=$(find "$target_home" -name '*.backup-*' -print | sort)
create_symlinks "$fixture_repo" "$target_home" 1 >/dev/null
test "$before" = "$(find "$target_home" -name '*.backup-*' -print | sort)"

# A second conflict gets its own backup, even within the same second.
rm "$target_home/.zshrc"
printf 'second shell\n' > "$target_home/.zshrc"
create_symlinks "$fixture_repo" "$target_home" 1 >/dev/null
test "$(find "$target_home" -name '.zshrc.backup-*' | wc -l | tr -d ' ')" = 2
grep -qx 'original shell' "$target_home"/.zshrc.backup-*/original
grep -qx 'second shell' "$target_home"/.zshrc.backup-*/original

remove_symlinks "$fixture_repo" "$target_home" >/dev/null
test ! -L "$target_home/.zshrc"
test ! -L "$target_home/.config/rio/config.toml"
grep -qx 'local theme' "$target_home/.config/rio/theme.toml"
test ! -e "$target_home/.config/lazygit/config.yml"
grep -qx 'local lazygit state' "$target_home/.config/lazygit/state.yml"
test ! -e "$target_home/.config/gh/config.yml"
grep -qx 'local auth sentinel' "$target_home/.config/gh/hosts.yml"
grep -qx 'original shell' "$target_home"/.zshrc.backup-*/original

# Setup and uninstall must leave retired configurations untouched.
test "$(readlink "$target_home/.config/sheldon")" = "$fixture_repo/.config/sheldon"
test "$(readlink "$target_home/.tmux.conf")" = "$fixture_repo/.tmux.conf"
test ! -L "$target_home/.local/bin/pkgupd"

# Restore the original personal config using the documented backup procedure.
for backup in "$target_home"/.zshrc.backup-*/original; do
    if grep -qx 'original shell' "$backup"; then
        mv "$backup" "$target_home/.zshrc"
        break
    fi
done
grep -qx 'original shell' "$target_home/.zshrc"

# Upgrade direct links after the old checkout paths have disappeared.
direct_home="$TMP_ROOT/direct"
mkdir -p "$direct_home"
while read -r dest source; do
    mkdir -p "$(dirname "$direct_home/$dest")"
    if [ "$dest" = .config/lazygit/config.yml ]; then
        dest=.config/lazygit
    fi
    ln -s "$fixture_repo/$dest" "$direct_home/$dest"
done < "$expected_links"
create_symlinks "$fixture_repo" "$direct_home" 0 >/dev/null
while read -r dest source; do
    test "$(readlink "$direct_home/$dest")" = "$fixture_repo/$source"
done < "$expected_links"

# Migrate old directory links while preserving service state and its permissions.
legacy_home="$TMP_ROOT/legacy"
mkdir -p "$legacy_home/.config" "$fixture_repo/.config/"{gh,lazygit}
printf 'legacy auth sentinel\n' > "$fixture_repo/.config/gh/hosts.yml"
chmod 600 "$fixture_repo/.config/gh/hosts.yml"
printf 'legacy lazygit state\n' > "$fixture_repo/.config/lazygit/state.yml"
ln -s state.yml "$fixture_repo/.config/lazygit/state-link"
for service in gh lazygit; do
    ln -s "$fixture_repo/.config/$service" "$legacy_home/.config/$service"
done
create_symlinks "$fixture_repo" "$legacy_home" 0 >/dev/null
for service in gh lazygit; do
    test ! -L "$legacy_home/.config/$service"
    test "$(readlink "$legacy_home/.config/$service/config.yml")" = "$fixture_repo/config/$service/config.yml"
    test "$(readlink "$legacy_home/.config/$service".backup-*/original)" = "$fixture_repo/.config/$service"
    test ! -e "$fixture_repo/.config/$service/config.yml"
done
grep -qx 'legacy auth sentinel' "$legacy_home/.config/gh/hosts.yml"
test -n "$(find "$legacy_home/.config/gh/hosts.yml" -perm 600 -print)"
test "$(readlink "$legacy_home/.config/lazygit/state-link")" = state.yml
grep -qx 'legacy lazygit state' "$legacy_home/.config/lazygit/state-link"
remove_symlinks "$fixture_repo" "$legacy_home" >/dev/null
grep -qx 'legacy auth sentinel' "$legacy_home/.config/gh/hosts.yml"
grep -qx 'legacy auth sentinel' "$fixture_repo/.config/gh/hosts.yml"
grep -qx 'legacy lazygit state' "$legacy_home/.config/lazygit/state.yml"
grep -qx 'legacy lazygit state' "$fixture_repo/.config/lazygit/state.yml"

# Uninstall also safely handles unmigrated directory links and dangling leaf links.
unmigrated_home="$TMP_ROOT/unmigrated"
mkdir -p "$unmigrated_home/.config"
for service in gh lazygit; do
    ln -s "$fixture_repo/.config/$service" "$unmigrated_home/.config/$service"
done
ln -s "$fixture_repo/.zshrc" "$unmigrated_home/.zshrc"
remove_symlinks "$fixture_repo" "$unmigrated_home" >/dev/null
test ! -L "$unmigrated_home/.config/gh"
test ! -L "$unmigrated_home/.config/lazygit"
test ! -L "$unmigrated_home/.zshrc"
grep -qx 'legacy auth sentinel' "$fixture_repo/.config/gh/hosts.yml"
grep -qx 'legacy lazygit state' "$fixture_repo/.config/lazygit/state.yml"

# Unrelated directory links stay untouched, even with --force.
external_home="$TMP_ROOT/external"
mkdir -p "$external_home/.config" "$TMP_ROOT/other-gh"
printf 'external config\n' > "$TMP_ROOT/other-gh/config.yml"
ln -s "$TMP_ROOT/other-gh" "$external_home/.config/gh"
create_symlinks "$fixture_repo" "$external_home" 1 >/dev/null
remove_symlinks "$fixture_repo" "$external_home" >/dev/null
test "$(readlink "$external_home/.config/gh")" = "$TMP_ROOT/other-gh"
grep -qx 'external config' "$TMP_ROOT/other-gh/config.yml"

# Retired options must fail before touching dotfiles, Codex, or Windows configuration.
cancel_home="$TMP_ROOT/cancel"
codex_home="$TMP_ROOT/codex-home"
legacy_codex_link="$REPO_ROOT/codex/AGENTS.md"
mkdir -p "$cancel_home" "$codex_home"
ln -s "$REPO_ROOT/config/zsh/.zshrc" "$cancel_home/.zshrc"
ln -s "$legacy_codex_link" "$codex_home/AGENTS.md"
cp "$REPO_ROOT/config/wsl/.wslconfig" "$cancel_home/.wslconfig"

run_uninstall() {
    HOME="$cancel_home" XDG_DATA_HOME="$TMP_ROOT/data" XDG_STATE_HOME="$TMP_ROOT/state" \
        DOTFILES_TEST_WSL=1 WSL_CONFIG_DEST="$cancel_home/.wslconfig" "$REPO_ROOT/uninstall.sh" "$@"
}

for option in --packages --codex-only; do
    status=0
    CODEX_HOME="$codex_home" run_uninstall "$option" > "$TMP_ROOT/uninstall.log" 2>&1 || status=$?
    test "$status" -eq 2
    test "$(readlink "$cancel_home/.zshrc")" = "$REPO_ROOT/config/zsh/.zshrc"
    test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
    cmp "$REPO_ROOT/config/wsl/.wslconfig" "$cancel_home/.wslconfig"
done

# Ordinary uninstall leaves existing Codex links alone and does not create a default home.
CODEX_HOME="$codex_home" run_uninstall
test ! -L "$cancel_home/.zshrc"
test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
cmp "$REPO_ROOT/config/wsl/.wslconfig" "$cancel_home/.wslconfig"
ln -s "$REPO_ROOT/config/zsh/.zshrc" "$cancel_home/.zshrc"
unset CODEX_HOME
run_uninstall
test ! -L "$cancel_home/.zshrc"
test ! -e "$cancel_home/.codex"
test ! -L "$cancel_home/.codex"

echo "Dotfile backup, migration, and uninstall tests passed."
