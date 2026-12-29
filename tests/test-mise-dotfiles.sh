#!/bin/bash
set -Eeuo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mise-dotfiles-test.XXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'if [ -f "$tmp/deploy.log" ]; then cat "$tmp/deploy.log" >&2; fi' ERR
checkout="$tmp/checkout with spaces"
expected_links="$repo_root/tests/fixtures/dotfile-links.txt"
mkdir -p "$checkout/scripts/lib" "$tmp/bin" "$tmp/tmp"
case "$#:${1-}" in
    0:) cp "$repo_root/tests/fixtures/mise-dot-apply.sh" "$tmp/bin/mise"
        chmod +x "$tmp/bin/mise" ;;
    2:--real-mise) test -x "$2"; ln -s "$2" "$tmp/bin/mise" ;;
    *) echo "Usage: $0 [--real-mise /absolute/path/to/mise]" >&2; exit 2 ;;
esac
cp "$repo_root/dotfiles.toml" "$checkout/"
cp "$repo_root/scripts/lib/dotfiles.sh" "$checkout/scripts/lib/"
cp "$repo_root/scripts/migrate-config.py" "$checkout/scripts/"
while read -r dest source_file; do
    case "$dest" in
        .config/nvim) mkdir -p "$checkout/$source_file"
            printf 'managed editor\n' > "$checkout/$source_file/init.lua" ;;
        *) mkdir -p "$(dirname "$checkout/$source_file")"
            printf 'managed config\n' > "$checkout/$source_file" ;;
    esac
done < "$expected_links"

run_link_operation() {
    env -i HOME="$target_home" PATH="$tmp/bin:/usr/bin:/bin:/usr/sbin:/sbin" TMPDIR="$tmp/tmp" \
        XDG_CONFIG_HOME="$target_home/xdg" XDG_DATA_HOME="$target_home/data" \
        XDG_CACHE_HOME="$target_home/cache" XDG_STATE_HOME="$target_home/state" \
        DOTFILES_TEST_CHECKOUT="$checkout" DOTFILES_TEST_LINKS="$expected_links" \
        DOTFILES_TEST_DOT_RESULT="${DOTFILES_TEST_DOT_RESULT:-}" \
        bash -eu -s -- "$checkout" "$@" > "$tmp/deploy.log" 2>&1 <<'BASH'
checkout=$1
operation=$2
shift 2
# shellcheck source=scripts/lib/dotfiles.sh
source "$checkout/scripts/lib/dotfiles.sh"
"$operation" "$checkout" "$HOME" "$@"
BASH
}

deploy() {
    run_link_operation deploy_dotfiles "$1" other
}

assert_links() {
    while read -r dest source_file; do
        case "$dest" in .config/mise/config.toml|"${1-}") continue ;; esac
        test "$(readlink "$target_home/$dest")" = "$checkout/$source_file"
    done < "$expected_links"
}

# First placement and repeat use checkout paths and leave the personal mise config alone.
target_home="$tmp/home with spaces"
mkdir -p "$target_home/xdg/mise" "$target_home/.config/gh"
printf '[dotfiles]\n"~/.zshrc" = "config.toml"\n' > "$target_home/xdg/mise/config.toml"
cp "$target_home/xdg/mise/config.toml" "$tmp/personal-mise"
printf 'authentication fixture\n' > "$target_home/.config/gh/hosts.yml"
chmod 600 "$target_home/.config/gh/hosts.yml"
deploy 0
assert_links
printf 'checkout changed\n' > "$checkout/config/zsh/.zshrc"
grep -qx 'checkout changed' "$target_home/.zshrc"
deploy 1
assert_links
test -z "$(find "$target_home" -name '*.backup-*' -print)"
cmp "$tmp/personal-mise" "$target_home/xdg/mise/config.toml"
run_link_operation remove_symlinks
while read -r dest source_file; do
    test ! -L "$target_home/$dest"
    test -e "$checkout/$source_file"
done < "$expected_links"
grep -qx 'authentication fixture' "$target_home/.config/gh/hosts.yml"
test -n "$(find "$target_home/.config/gh/hosts.yml" -perm 600 -print)"

# Force may replace a conflicting leaf, while an unrelated parent remains untouched.
target_home="$tmp/conflicts"
mkdir -p "$target_home/.config" "$tmp/external"
printf 'personal shell\n' > "$target_home/.zshrc"
ln -s missing-relative-target "$target_home/.zshenv"
ln -s "$tmp/external" "$target_home/.config/gh"
printf 'external config\n' > "$tmp/external/config.yml"
deploy 0
grep -qx 'personal shell' "$target_home/.zshrc"
test "$(readlink "$target_home/.zshenv")" = missing-relative-target
test -z "$(find "$target_home" -name '*.backup-*' -print)"
deploy 1
assert_links .config/gh/config.yml
grep -qx 'personal shell' "$target_home"/.zshrc.backup-*/original
test "$(readlink "$target_home"/.zshenv.backup-*/original)" = missing-relative-target
run_link_operation remove_symlinks
test "$(readlink "$target_home/.config/gh")" = "$tmp/external"
grep -qx 'external config' "$tmp/external/config.yml"
mv "$target_home"/.zshrc.backup-*/original "$target_home/.zshrc"
mv "$target_home"/.zshenv.backup-*/original "$target_home/.zshenv"
grep -qx 'personal shell' "$target_home/.zshrc"
test "$(readlink "$target_home/.zshenv")" = missing-relative-target

# Default installation migrates both snapshot and checkout links without forcing.
target_home="$tmp/legacy"
snapshot="$target_home/data/dotfiles/releases/old"
mkdir -p "$snapshot" "$checkout/.config/gh" "$target_home/.config"
printf 'snapshot shell\n' > "$snapshot/.zshrc"
ln -s "$snapshot" "$target_home/data/dotfiles/current"
ln -s "$target_home/data/dotfiles/current/.zshrc" "$target_home/.zshrc"
ln -s "$checkout/.zshenv" "$target_home/.zshenv"
printf 'legacy authentication fixture\n' > "$checkout/.config/gh/hosts.yml"
chmod 600 "$checkout/.config/gh/hosts.yml"
ln -s "$checkout/.config/gh" "$target_home/.config/gh"
deploy 0
assert_links
test "$(readlink "$target_home"/.zshrc.backup-*/original)" = "$target_home/data/dotfiles/current/.zshrc"
test "$(readlink "$target_home"/.zshenv.backup-*/original)" = "$checkout/.zshenv"
test ! -L "$target_home/.config/gh"
grep -qx 'legacy authentication fixture' "$target_home/.config/gh/hosts.yml"
test -n "$(find "$target_home/.config/gh/hosts.yml" -perm 600 -print)"
run_link_operation remove_symlinks
test ! -L "$target_home/.zshrc"
test ! -L "$target_home/.zshenv"
test ! -L "$target_home/.config/gh/config.yml"
grep -qx 'snapshot shell' "$snapshot/.zshrc"
grep -qx 'legacy authentication fixture' "$target_home/.config/gh/hosts.yml"
grep -qx 'legacy authentication fixture' "$checkout/.config/gh/hosts.yml"

if [ "$#" -eq 0 ]; then
    # Test the failure contract with a mise fixture that does not report success reliably.
    for result in failure no-link failure-after-link; do
        target_home="$tmp/$result"
        mkdir "$target_home"
        if [ "$result" = no-link ]; then
            ln -s missing-relative-target "$target_home/.zshrc"
            want=1
        else
            printf 'personal shell\n' > "$target_home/.zshrc"
            want=48
        fi
        status=0
        DOTFILES_TEST_DOT_RESULT="$result" deploy 1 || status=$?
        test "$status" -eq "$want"
        if [ "$result" = no-link ]; then
            test "$(readlink "$target_home/.zshrc")" = missing-relative-target
        else
            test ! -L "$target_home/.zshrc"
            grep -qx 'personal shell' "$target_home/.zshrc"
        fi
        test ! -e "$target_home/.zshenv"
        test ! -L "$target_home/.zshenv"
        test -z "$(find "$target_home" -name '.zshrc.backup-*' -print)"
    done

    # Preserve both the unexpected entry and the original so the user can recover.
    target_home="$tmp/unexpected link"
    mkdir "$target_home"
    printf 'personal shell\n' > "$target_home/.zshrc"
    status=0
    DOTFILES_TEST_DOT_RESULT=unexpected-link deploy 1 || status=$?
    test "$status" -eq 1
    test "$(readlink "$target_home/.zshrc")" = "$checkout/config/zsh/.zshenv"
    test ! -e "$target_home/.zshenv"
    test ! -L "$target_home/.zshenv"
    backups=("$target_home"/.zshrc.backup-*/original)
    test "${#backups[@]}" -eq 1
    cmp "${backups[0]}" <(printf 'personal shell\n')
    grep -Fxq "Error: Could not restore $target_home/.zshrc automatically. The original is at ${backups[0]}." \
        "$tmp/deploy.log"
    recovery=$(printf 'mv %q %q' "${backups[0]}" "$target_home/.zshrc")
    grep -Fxq "Move any existing entry aside before restoring the original with \`$recovery\`." "$tmp/deploy.log"
fi

echo 'mise dotfile placement, conflict handling, and removal passed.'
