#!/bin/bash
set -Eeuo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'cat "$tmp/output" >&2' ERR

checkout="$tmp/dotfiles"
bun_project="$checkout/packages/bun-lsp"
live_lsp="$tmp/data/dotfiles-lsp"
mkdir -p "$checkout/.local/bin" "$checkout/scripts/lib" "$bun_project" "$live_lsp" "$tmp/home/.local/bin" "$tmp/bin"
cp "$root/.local/bin/pkgupd" "$checkout/.local/bin/pkgupd"
cp "$root/scripts/lib/dotfiles.sh" "$checkout/scripts/lib/dotfiles.sh"
ln -s "$checkout/.local/bin/pkgupd" "$tmp/home/.local/bin/pkgupd"
cp "$root/packages/bun-lsp/"{package.json,bun.lock,bunfig.toml} "$bun_project/"
cp "$bun_project/"{package.json,bun.lock,bunfig.toml} "$live_lsp/"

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
    'bun update --lockfile-only --ignore-scripts --minimum-release-age 604800')
        test ! . -ef "$BUN_PROJECT"
        test ! . -ef "$XDG_DATA_HOME/dotfiles-lsp"
        for file in package.json bun.lock bunfig.toml; do cmp "$file" "$BUN_PROJECT/$file"; done
        if [ "$BUN_UPDATE_CHANGES" -eq 1 ]; then
            printf '{"name":"mocked-manifest-change"}\n' > package.json
            printf 'mocked-lock-change\n' >> bun.lock
        fi ;;
    'bun audit')
        test ! . -ef "$BUN_PROJECT"
        test ! . -ef "$XDG_DATA_HOME/dotfiles-lsp"
        grep -Fxq '{"name":"mocked-manifest-change"}' package.json
        grep -Fxq 'mocked-lock-change' bun.lock
        cmp bunfig.toml "$BUN_PROJECT/bunfig.toml" ;;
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
        BUN_UPDATE_CHANGES="${BUN_UPDATE_CHANGES:-1}" \
        BREW_OUTDATED="${BREW_OUTDATED-neovim (1.0) < 2.0}" BREW_UNUSED="${BREW_UNUSED-unused-brew}" \
        "$tmp/home/.local/bin/pkgupd" "$@" > "$tmp/output" 2>&1
}

expect_calls() {
    printf '%s\n' "$@" | diff -u - "$tmp/calls"
}

expect_original_bun_files() {
    local file
    for file in package.json bun.lock bunfig.toml; do
        cmp "$root/packages/bun-lsp/$file" "$bun_project/$file"
        cmp "$root/packages/bun-lsp/$file" "$live_lsp/$file"
    done
}

expect_no_bun_apply_prompt() {
    ! grep -Fq '監査済みの変更を保存してLSPに適用しますか？' "$tmp/output"
}

brew_preview=('brew update' 'brew outdated --verbose')
brew_cleanup=('brew cleanup' 'brew autoremove --dry-run')
apt_preview=('sudo apt-get update' 'apt list --upgradable')
apt_cleanup=('sudo apt-get autoclean' 'sudo apt-get --simulate autoremove')
uv_preview='uv tool list --outdated --exclude-newer 7 days'
decline_other_upgrades=("${brew_preview[@]}" "${brew_cleanup[@]}" "${apt_preview[@]}" "${apt_cleanup[@]}" "$uv_preview")
generate_bun_candidate=$'n\nn\nn\nn\nn\ny'
bun_update='bun update --lockfile-only --ignore-scripts --minimum-release-age 604800'

cd "$tmp"

# In Homebrew-only mode, Linux must skip APT and all optional managers.
run_pkgupd --homebrew-only <<< $'y\ny'
expect_calls "${brew_preview[@]}" 'brew upgrade' "${brew_cleanup[@]}" 'brew autoremove'
grep -Fq 'neovim (1.0) < 2.0' "$tmp/output"
grep -Fq 'unused-brew' "$tmp/output"
grep -Fq 'brew upgrade で実行時点の更新対象をすべて' "$tmp/output"
grep -Fq 'brew autoremove で実行時点の不要な依存をすべて' "$tmp/output"

# The default response and EOF both decline upgrades and removals.
run_pkgupd <<< $'\n\n\n\n\n\n\n\n'
expect_calls "${decline_other_upgrades[@]}"
run_pkgupd < /dev/null
expect_calls "${decline_other_upgrades[@]}"
expect_original_bun_files

# A candidate with no changes skips audit and the apply prompt.
BUN_UPDATE_CHANGES=0 run_pkgupd <<< "$generate_bun_candidate"$'\ny'
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'sheldon lock --update'
expect_no_bun_apply_prompt
expect_original_bun_files

# Declining the audited candidate leaves both managed projects untouched.
run_pkgupd <<< "$generate_bun_candidate"$'\nn\ny'
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'bun audit' 'sheldon lock --update'
grep -Fq '+{"name":"mocked-manifest-change"}' "$tmp/output"
grep -Fq '+mocked-lock-change' "$tmp/output"
grep -Fq '監査済みの変更を保存してLSPに適用しますか？' "$tmp/output"
expect_original_bun_files

# A conflicting live configuration stops before calling Bun.
printf '[install]\nminimumReleaseAge = 86400\n' > "$tmp/custom-bunfig"
cp "$tmp/custom-bunfig" "$live_lsp/bunfig.toml"
status=0
run_pkgupd <<< "$generate_bun_candidate"$'\ny\ny' || status=$?
test "$status" -ne 0
expect_calls "${decline_other_upgrades[@]}"
grep -Fq 'bunfig.toml' "$tmp/output"
# Conditional callers suppress errexit inside the installer.
(
    # shellcheck source=scripts/lib/dotfiles.sh
    source "$checkout/scripts/lib/dotfiles.sh"
    export PATH="$tmp/bin:/usr/bin:/bin" XDG_DATA_HOME="$tmp/data"
    if install_bun_language_servers "$checkout" 0 2>"$tmp/rejection"; then
        exit 1
    fi
    grep -Fq 'bunfig.toml' "$tmp/rejection"
)
cmp "$tmp/custom-bunfig" "$live_lsp/bunfig.toml"
cp "$root/packages/bun-lsp/bunfig.toml" "$live_lsp/bunfig.toml"
expect_original_bun_files

printf 'not a directory\n' > "$live_lsp/node_modules"
status=0
run_pkgupd <<< "$generate_bun_candidate"$'\ny' || status=$?
test "$status" -ne 0
expect_calls "${decline_other_upgrades[@]}"
grep -Fq 'node_modules' "$tmp/output"
mv "$live_lsp/node_modules" "$tmp/rejected-node-modules"
expect_original_bun_files

# Audit failures stop before the apply prompt even when more input is available.
status=0
FAIL_AT='bun audit' run_pkgupd <<< "$generate_bun_candidate"$'\ny\ny' || status=$?
test "$status" -eq 35
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'bun audit'
expect_no_bun_apply_prompt
expect_original_bun_files

# Approve upgrades while declining orphan removal, then opt into the other managers.
run_pkgupd <<< $'Y\nn\ny\nn\ny\ny\ny\ny\ny\ny'
expect_calls "${brew_preview[@]}" 'brew upgrade' "${brew_cleanup[@]}" \
    "${apt_preview[@]}" 'sudo apt-get upgrade' "${apt_cleanup[@]}" \
    "$uv_preview" 'uv tool upgrade --all --no-build --exclude-newer 7 days' \
    "$bun_update" 'bun audit' 'bun install --frozen-lockfile --ignore-scripts' \
    'sheldon lock --update' 'nvim -c Lazy check' 'nvim -c MasonUpdate -c Mason'
grep -Fq 'fixture/jammy 2.0' "$tmp/output"
grep -Fq 'unused-apt' "$tmp/output"
grep -Fxq '{"name":"mocked-manifest-change"}' "$bun_project/package.json"
grep -Fxq 'mocked-lock-change' "$bun_project/bun.lock"
cmp "$root/packages/bun-lsp/bunfig.toml" "$bun_project/bunfig.toml"

# Declining each upgrade must not count as consent for the next prompt.
run_pkgupd <<< $'n\ny\nn\nY'
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" 'brew autoremove' \
    "${apt_preview[@]}" "${apt_cleanup[@]}" 'sudo apt-get autoremove' "$uv_preview"

TEST_OS=Darwin run_pkgupd < /dev/null
expect_calls "${brew_preview[@]}" "${brew_cleanup[@]}" "$uv_preview"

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
