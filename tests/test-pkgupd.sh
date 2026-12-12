#!/bin/bash
set -Eeuo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'cat "$tmp/output" >&2' ERR

checkout="$tmp/dotfiles"
bun_project="$checkout/packages/bun-lsp"
lsp_dir="$tmp/data/dotfiles-lsp"
mkdir -p "$checkout/.local/bin" "$checkout/scripts/lib" "$bun_project" "$lsp_dir" "$tmp/home/.local/bin" "$tmp/bin"
cp "$root/.local/bin/pkgupd" "$checkout/.local/bin/pkgupd"
cp "$root/scripts/lib/dotfiles.sh" "$checkout/scripts/lib/dotfiles.sh"
ln -s "$checkout/.local/bin/pkgupd" "$tmp/home/.local/bin/pkgupd"
cp "$root/packages/bun-lsp/"{package.json,bun.lock,bunfig.toml} "$bun_project/"
cp "$bun_project/"{package.json,bun.lock,bunfig.toml} "$lsp_dir/"

cat > "$tmp/bin/manager" <<'MOCK'
#!/bin/bash
set -euo pipefail
tool=${0##*/}
if [ "$tool" = uname ]; then
    printf '%s\n' "$TEST_OS"
    exit 0
fi
call="$tool $*"
printf '%s\n' "$call" >> "$LOG"
if [ "$call" = "$FAIL_AT" ]; then
    exit 35
fi
case "$call" in
    'brew update') ;;
    'brew cleanup') test "$HOMEBREW_NO_AUTOREMOVE" = 1 ;;
    'brew outdated --verbose') printf '%s' "$BREW_OUTDATED" ;;
    'brew upgrade')
        test "$HOMEBREW_NO_INSTALL_CLEANUP" = 1
        test "$HOMEBREW_NO_AUTOREMOVE" = 1
        test "$HOMEBREW_NO_AUTO_UPDATE" = 1 ;;
    'brew autoremove --dry-run') printf '%s' "$BREW_UNUSED" ;;
    'brew autoremove') ;;
    'sudo apt-get update'|'sudo apt-get upgrade'|'sudo apt-get autoclean'|'sudo apt-get autoremove') ;;
    'apt list --upgradable') printf 'Listing...\nfixture/jammy 2.0 amd64 [upgradable from: 1.0]\n' ;;
    'sudo apt-get --simulate autoremove')
        printf 'Reading package lists...\nRemv unused-apt [1.0]\n' ;;
    'uv tool list --outdated --exclude-newer 7 days')
        test "$#" -eq 5
        printf 'pre-commit v4.7.0 -> v4.8.0\n' ;;
    'uv tool upgrade --all --no-build --exclude-newer 7 days') test "$#" -eq 6 ;;
    'bun update --dry-run --ignore-scripts --minimum-release-age 604800')
        test . -ef "$BUN_PROJECT"
        printf 'Updated pyright in dry run\n' ;;
    'bun update --lockfile-only --ignore-scripts --minimum-release-age 604800')
        test . -ef "$BUN_PROJECT"
        printf 'mocked lock change\n' >> bun.lock ;;
    'bun install --frozen-lockfile --ignore-scripts')
        test . -ef "$XDG_DATA_HOME/dotfiles-lsp"
        for file in package.json bun.lock bunfig.toml; do cmp "$file" "$BUN_PROJECT/$file"; done ;;
    'sheldon lock --update'|'nvim -c Lazy check'|'nvim -c MasonUpdate -c Mason') ;;
    *) printf 'Unexpected command: %s\n' "$call" >&2; exit 99 ;;
esac
MOCK
chmod +x "$tmp/bin/manager"
for tool in uname brew apt apt-get sudo uv bun sheldon nvim; do
    ln -s manager "$tmp/bin/$tool"
done

run_pkgupd() {
    : > "$tmp/calls"
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" \
        TEST_OS="${TEST_OS:-Linux}" FAIL_AT="${FAIL_AT:-}" LOG="$tmp/calls" BUN_PROJECT="$bun_project" \
        BREW_OUTDATED="${BREW_OUTDATED-neovim (1.0) < 2.0}" BREW_UNUSED="${BREW_UNUSED-unused-brew}" \
        "$tmp/home/.local/bin/pkgupd" "$@" > "$tmp/output" 2>&1
}

expect_calls() {
    printf '%s\n' "$@" | diff -u - "$tmp/calls"
}

brew_preview=('brew update' 'brew outdated --verbose')
brew_cleanup=('brew cleanup' 'brew autoremove --dry-run')
apt_preview=('sudo apt-get update' 'apt list --upgradable')
apt_cleanup=('sudo apt-get autoclean' 'sudo apt-get --simulate autoremove')
uv_preview='uv tool list --outdated --exclude-newer 7 days'
bun_preview='bun update --dry-run --ignore-scripts --minimum-release-age 604800'
bun_apply='bun update --lockfile-only --ignore-scripts --minimum-release-age 604800'

cd "$tmp"

# In Homebrew-only mode, Linux must skip APT and all optional managers.
run_pkgupd --homebrew-only <<< $'y\ny'
expect_calls "${brew_preview[@]}" 'brew upgrade' "${brew_cleanup[@]}" 'brew autoremove'
grep -Fq 'neovim (1.0) < 2.0' "$tmp/output"
grep -Fq 'unused-brew' "$tmp/output"

# The default response and EOF both decline upgrades and removals.
run_pkgupd <<< $'\n\n\n\n\n\n\n\n'
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" "${apt_preview[@]}" "${apt_cleanup[@]}" \
    "$uv_preview" "$bun_preview"
run_pkgupd < /dev/null
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" "${apt_preview[@]}" "${apt_cleanup[@]}" \
    "$uv_preview" "$bun_preview"

# Approve upgrades while declining orphan removal, then opt into the other managers.
run_pkgupd <<< $'Y\nn\ny\nn\ny\ny\ny\ny\ny'
expect_calls "${brew_preview[@]}" 'brew upgrade' "${brew_cleanup[@]}" \
    "${apt_preview[@]}" 'sudo apt-get upgrade' "${apt_cleanup[@]}" \
    "$uv_preview" 'uv tool upgrade --all --no-build --exclude-newer 7 days' \
    "$bun_preview" "$bun_apply" 'bun install --frozen-lockfile --ignore-scripts' \
    'sheldon lock --update' 'nvim -c Lazy check' 'nvim -c MasonUpdate -c Mason'
grep -Fq 'fixture/jammy 2.0' "$tmp/output"
grep -Fq 'unused-apt' "$tmp/output"

# Declining each upgrade must not count as consent for the next prompt.
run_pkgupd <<< $'n\ny\nn\nY'
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" 'brew autoremove' \
    "${apt_preview[@]}" "${apt_cleanup[@]}" 'sudo apt-get autoremove' "$uv_preview" "$bun_preview"

TEST_OS=Darwin run_pkgupd < /dev/null
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" "$uv_preview" "$bun_preview"

BREW_OUTDATED='' BREW_UNUSED='' run_pkgupd --homebrew-only <<< y
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}"

# Failures propagate and prevent later operations.
status=0
FAIL_AT='brew outdated --verbose' run_pkgupd <<< y || status=$?
test "$status" -eq 35
expect_calls "${brew_preview[@]}"
status=0
FAIL_AT='sudo apt-get --simulate autoremove' run_pkgupd < /dev/null || status=$?
test "$status" -eq 35
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" "${apt_preview[@]}" "${apt_cleanup[@]}"

echo 'pkgupd confirms upgrades and orphan removal separately, uses manager-native commands, and propagates failures.'
