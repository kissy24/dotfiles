#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd -P)
mise=$(command -v mise)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mise-dotfiles-test.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT

checkout="$tmp/checkout with spaces"
target_home="$tmp/home with spaces"
config_home="$target_home/xdg"
mkdir -p "$checkout" "$tmp/xdg/mise/conf.d" "$target_home/.config/lazygit" "$tmp/gh" "$tmp/tmp"
cp -R "$repo_root/"{mise.toml,config,bin} "$checkout/"
ln -s "$tmp/xdg" "$config_home"
ln -s "$tmp/gh" "$target_home/.config/gh"
printf 'authentication fixture\n' > "$tmp/gh/hosts.yml"
chmod 600 "$tmp/gh/hosts.yml"
printf 'personal state\n' > "$target_home/.config/lazygit/state.yml"
printf '[tools]\nnode = "22"\n' > "$tmp/personal.toml"
cp "$tmp/personal.toml" "$config_home/mise/conf.d/local.toml"

run_mise() {
    env -i HOME="$target_home" PATH="/usr/bin:/bin:/usr/sbin:/sbin" TMPDIR="$tmp/tmp" \
        XDG_CONFIG_HOME="$config_home" XDG_DATA_HOME="$target_home/data" \
        XDG_CACHE_HOME="$target_home/cache" XDG_STATE_HOME="$target_home/state" \
        "$mise" -C "$checkout" "$@"
}

main_config="$config_home/mise/config.toml"
run_mise trust "$checkout/mise.toml"
run_mise dot apply
test "$main_config" -ef "$checkout/config/mise/config.toml"
test "$target_home/.config/nvim" -ef "$checkout/config/nvim"
test "$tmp/gh/config.yml" -ef "$checkout/config/gh/config.yml"
test ! -e "$target_home/.config/mise"
printf 'checkout changed\n' > "$checkout/config/zsh/.zshrc"
cmp "$target_home/.zshrc" <(printf 'checkout changed\n')

run_mise dot apply
test "$main_config" -ef "$checkout/config/mise/config.toml"
test "$target_home/.zshrc" -ef "$checkout/config/zsh/.zshrc"

# A regular file is preserved on failure and replaced only by explicit force.
unlink "$target_home/.zshrc"
printf 'personal shell\n' > "$target_home/.zshrc"
if run_mise dot apply; then
    echo 'Expected mise dot apply to fail when .zshrc already exists.' >&2
    exit 1
fi
test ! -L "$target_home/.zshrc"
cmp "$target_home/.zshrc" <(printf 'personal shell\n')
run_mise dot apply --force
test "$target_home/.zshrc" -ef "$checkout/config/zsh/.zshrc"

run_mise dot unapply --yes
for destination in "$main_config" "$target_home/.zshrc" "$target_home/.config/nvim" "$tmp/gh/config.yml"; do
    test ! -e "$destination"
    test ! -L "$destination"
done
cmp "$tmp/personal.toml" "$config_home/mise/conf.d/local.toml"
test "$(readlink "$config_home")" = "$tmp/xdg"
test "$(readlink "$target_home/.config/gh")" = "$tmp/gh"
cmp "$tmp/gh/hosts.yml" <(printf 'authentication fixture\n')
test -n "$(find "$tmp/gh/hosts.yml" -perm 600 -print)"
cmp "$target_home/.config/lazygit/state.yml" <(printf 'personal state\n')
test -d "$checkout/config/nvim"

echo 'mise dotfile placement, conflict handling, and removal passed.'
