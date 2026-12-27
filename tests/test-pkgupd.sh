#!/bin/bash
set -Eeuo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'cat "$tmp/output" >&2' ERR

checkout="$tmp/dotfiles"
bun_project="$checkout/packages/bun-lsp"
live_lsp="$tmp/data/dotfiles-lsp"
mkdir -p "$checkout/bin" "$checkout/scripts/lib" "$checkout/config/mise" "$tmp/project" "$bun_project" "$live_lsp" "$tmp/home/.local/bin" "$tmp/bin"
mkdir -p "$checkout/config/nvim" "$tmp/home/.config" "$tmp/personal-config/nvim"
ln -s "$checkout/config/nvim" "$tmp/home/.config/nvim"
cp "$root/bin/pkgupd" "$checkout/bin/pkgupd"
cp "$root/scripts/lib/"*.sh "$checkout/scripts/lib/"
cp "$root/config/mise/config.toml" "$checkout/config/mise/config.toml"
cp "$root/config/mise/dev.toml" "$checkout/config/mise/dev.toml"
cp "$root/packages/apt.txt" "$checkout/packages/apt.txt"
printf '[tools]\nnode = "latest"\n[env]\nUNTRUSTED_PROJECT = "yes"\n' > "$tmp/project/mise.toml"
ln -s "$checkout/bin/pkgupd" "$tmp/home/.local/bin/pkgupd"
cp "$root/packages/bun-lsp/"{package.json,bun.lock,bunfig.toml} "$bun_project/"
cp "$bun_project/"{package.json,bun.lock,bunfig.toml} "$live_lsp/"

# Route the Cask file checks to a fixture tree, including both Homebrew prefixes.
cat > "$tmp/isolated-bash" <<'BASH_ENV'
function [ {
    if builtin '[' "$#" -eq 3 ']'; then
        case "$1:$2" in
            -[defLx]:/opt/homebrew/*|-[defLx]:/usr/local/*|-[defLx]:/Applications/*|-[defLx]:/Library/Fonts/*)
                builtin '[' "$1" "$TEST_MAC_ROOT$2" "$3"
                return ;;
        esac
    fi
    builtin '[' "$@"
}
BASH_ENV

cat > "$tmp/bin/manager" <<'MOCK'
#!/bin/bash
set -euo pipefail
tool=${0##*/}
if [ "$tool" = uname ]; then
    printf '%s\n' "$TEST_OS"
    exit 0
fi
call="$tool $*"
if [ "$tool" = mise ] && [ "$*" != --version ]; then
    test "$PWD" = /
    test "$MISE_GLOBAL_CONFIG_FILE" -ef "$CHECKOUT/config/mise/config.toml"
    test "$MISE_CEILING_PATHS" = /
    if [ "$*" = 'outdated --json' ] || [ "$1" = install ]; then
        profile=common
        if [ "${MISE_SYSTEM_CONFIG_FILE:-}" -ef "$CHECKOUT/config/mise/dev.toml" ]; then
            profile=dev
        fi
        printf '%s\n' "$profile" >> "$PROFILE_LOG"
    fi
fi
printf '%s\n' "$call" >> "$LOG"
if [ "$call" = "$FAIL_AT" ]; then
    exit 35
fi
case "$call" in
    'mise --version') echo '2026.12.18 linux-x64 (2026-12-25)' ;;
    'mise version --json')
        printf '%s\n' '{"version":"2026.12.18 linux-x64 (2026-12-25)","latest":"2026.12.18"}' ;;
    'mise outdated --json')
        CANDIDATES="$TEST_MISE_UPDATES" python3 -c '
import json, os
outdated = {}
if os.environ["CANDIDATES"] == "yes":
    outdated["ripgrep"] = {
        "name": "ripgrep", "current": "14.0.0", "latest": "15.0.0",
        "source": {"type": "mise.toml", "path": os.environ["MISE_GLOBAL_CONFIG_FILE"]},
    }
    outdated["node"] = {
        "name": "node", "current": "23.0.0", "latest": "24.0.0",
        "source": {"type": "mise.toml", "path": os.environ["UNTRUSTED_CONFIG"]},
    }
    outdated["ruff"] = {
        "name": "ruff", "current": "0.14.0", "latest": "0.14.1",
        "source": {"type": "mise.toml", "path": os.path.join(os.environ["XDG_CONFIG_HOME"], "mise/conf.d/local.toml")},
    }
if os.environ["TEST_DEV_UPDATES"] == "yes":
    for name, current, latest in (("copilot", "1.0.0", "1.1.0"), ("osv-scanner", "2.0.0", "2.1.0")):
        outdated[name] = {
            "name": name, "current": current, "latest": latest,
            "source": {"type": "mise.toml", "path": os.path.join(os.environ["CHECKOUT"], "config/mise/dev.toml")},
        }
print(json.dumps(outdated))
' ;;
    'mise install --yes ripgrep@15.0.0') ;;
    'mise install --yes ripgrep@15.0.0 copilot@1.1.0 osv-scanner@2.1.0') ;;
    'mise bin-paths') printf '%s\n' "$MOCK_BIN" ;;
    'mise which uv'|'mise which bun'|'mise which nvim')
        if [ "$2" = "$TEST_MISMATCH_TOOL" ]; then
            printf '%s\n' "$MOCK_BIN/different-tool"
        else
            printf '%s/%s\n' "$MOCK_BIN" "$2"
        fi ;;
    'mise bootstrap packages status --json')
        if [ "$(grep -Fxc "$call" "$LOG")" -gt 1 ]; then
            if [ -n "$CASK_COMPETE_RECHECK" ]; then
                mkdir -p "$TEST_MAC_ROOT$CASK_COMPETE_RECHECK"
            fi
            printf '%s\n' "$CASK_STATUS_RECHECK"
        else
            printf '%s\n' "$CASK_STATUS"
        fi ;;
    'mise bootstrap packages upgrade --dry-run brew-cask:rio')
        if [ "$(grep -Fxc "$call" "$LOG")" -eq 2 ]; then
            printf '%s' "$CASK_RECHECK"
        else
            printf '%s' "$CASK_UPDATE"
        fi ;;
    'mise bootstrap packages upgrade --yes brew-cask:rio') ;;
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:rio brew-cask:font-udev-gothic-nf'|\
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:rio'|\
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:font-udev-gothic-nf') ;;
    'sudo apt-get update'|'sudo apt-get install --only-upgrade --no-remove -- git=2.0') ;;
    'apt list --upgradable') printf '%s\n' "$APT_UPGRADES" ;;
    'uv tool list --outdated --exclude-newer 7 days --color never')
        test "$#" -eq 7
        printf '%s\n' "$UV_UPGRADES" ;;
    'uv tool upgrade --no-build --exclude-newer 7 days pre-commit') test "$#" -eq 6 ;;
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
    'nvim -c Lazy check'|'nvim -c MasonUpdate -c Mason') ;;
    *) printf 'Unexpected command: %s\n' "$call" >&2; exit 99 ;;
esac
MOCK
chmod +x "$tmp/bin/manager"
printf '#!/bin/sh\necho 1000\n' > "$tmp/bin/id"
chmod +x "$tmp/bin/id"
for tool in uname apt apt-get sudo uv bun nvim; do
    ln -s manager "$tmp/bin/$tool"
done
cp "$tmp/bin/manager" "$tmp/home/.local/bin/mise"
cp "$tmp/bin/manager" "$tmp/bin/different-tool"

run_fixture() {
    : > "$tmp/calls"
    : > "$tmp/profiles"
    local cask_status='{"brew-cask":{"available":true,"packages":[]}}'
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" BASH_ENV="$tmp/isolated-bash" \
        TEST_OS="${TEST_OS:-Linux}" FAIL_AT="${FAIL_AT:-}" LOG="$tmp/calls" BUN_PROJECT="$bun_project" \
        TEST_MAC_ROOT="$tmp/macos" \
        XDG_CONFIG_HOME="${TEST_CONFIG_HOME:-$tmp/home/.config}" TEST_MISMATCH_TOOL="${TEST_MISMATCH_TOOL:-}" \
        BUN_UPDATE_CHANGES="${BUN_UPDATE_CHANGES:-1}" \
        MISE_GLOBAL_CONFIG_FILE="$tmp/project/mise.toml" CHECKOUT="$checkout" MOCK_BIN="$tmp/bin" \
        UNTRUSTED_CONFIG="$tmp/project/mise.toml" PROFILE_LOG="$tmp/profiles" TEST_DEV_UPDATES="${DEV_UPDATES:-no}" \
        TEST_MISE_UPDATES="${MISE_UPDATES-yes}" APT_UPGRADES="${APT_UPGRADES-$'Listing...\ngit/jammy 2.0 amd64 [upgradable from: 1.0]\nunmanaged-apt/jammy 2.0 amd64 [upgradable from: 1.0]'}" \
        UV_UPGRADES="${UV_UPGRADES-$'pre-commit v4.7.0 [latest: 4.8.0]\nunmanaged-uv v1.0 [latest: 2.0]'}" \
        CASK_STATUS="${CASK_STATUS-$cask_status}" \
        CASK_STATUS_RECHECK="${CASK_STATUS_RECHECK-${CASK_STATUS-$cask_status}}" \
        CASK_COMPETE_RECHECK="${CASK_COMPETE_RECHECK:-}" \
        CASK_UPDATE="${CASK_UPDATE:-}" CASK_RECHECK="${CASK_RECHECK-${CASK_UPDATE:-}}" \
        "$@" > "$tmp/output" 2>&1
}

run_pkgupd() {
    run_fixture "$tmp/home/.local/bin/pkgupd" "$@"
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

mise_preview=('mise --version' 'mise version --json' 'mise outdated --json')
mise_apply='mise install --yes ripgrep@15.0.0'
mise_env=('mise bin-paths' 'mise which uv' 'mise which bun')
apt_preview=('sudo apt-get update' 'apt list --upgradable')
uv_preview='uv tool list --outdated --exclude-newer 7 days --color never'
decline_other_upgrades=("${mise_preview[@]}" "${apt_preview[@]}" "${mise_env[@]}" "$uv_preview")
decline_before_bun=$'n\nn\nn'
bun_update='bun update --lockfile-only --ignore-scripts --minimum-release-age 604800'

cd "$tmp/project"

# The global update scope is independent of the project and --mise-only stops
# before optional managers. Only the version the user saw may be applied.
run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" "$mise_apply"
grep -Fq 'ripgrep' "$tmp/output"
grep -Fq '14.0.0' "$tmp/output"
grep -Fq '15.0.0' "$tmp/output"
grep -Fxq 'node = "latest"' "$tmp/project/mise.toml"

# A checkout may contain the development definitions even when the user has
# not enabled them. An unrelated symlink at that location is also unselected.
mise_fragments="$tmp/home/.config/mise/conf.d"
mkdir -p "$mise_fragments"
printf '[tools]\nruff = "latest"\n' > "$tmp/personal-mise.toml"
cp "$tmp/personal-mise.toml" "$mise_fragments/local.toml"
for selection in absent foreign; do
    if [ "$selection" = foreign ]; then
        ln -s "$tmp/personal-mise.toml" "$mise_fragments/dev.toml"
    fi
    DEV_UPDATES=yes run_pkgupd --mise-only <<< y
    expect_calls "${mise_preview[@]}" "$mise_apply"
    printf 'common\ncommon\n' | diff -u - "$tmp/profiles"
    if grep -Eq '(^|[[:space:]])(copilot|osv-scanner|node|ruff)[[:space:]]' "$tmp/output"; then exit 1; fi
done
test "$(readlink "$mise_fragments/dev.toml")" = "$tmp/personal-mise.toml"
unlink "$mise_fragments/dev.toml"

# Only the checkout-managed link can add dev candidates. The preview excludes
# personal and project tools and applies only the versions explicitly accepted.
ln -s "$checkout/config/mise/dev.toml" "$mise_fragments/dev.toml"
printf '\n' > "$tmp/empty-reply"
for reply in /dev/null "$tmp/empty-reply"; do
    DEV_UPDATES=yes run_pkgupd --mise-only < "$reply"
    expect_calls "${mise_preview[@]}"
    test "$(cat "$tmp/profiles")" = dev
    grep -Fxq 'copilot 1.0.0 -> 1.1.0' "$tmp/output"
    grep -Fxq 'osv-scanner 2.0.0 -> 2.1.0' "$tmp/output"
    if grep -Eq '(^|[[:space:]])(node|ruff)[[:space:]]' "$tmp/output"; then exit 1; fi
done
DEV_UPDATES=yes run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" "$mise_apply copilot@1.1.0 osv-scanner@2.1.0"
printf 'dev\ndev\n' | diff -u - "$tmp/profiles"
cmp "$tmp/personal-mise.toml" "$mise_fragments/local.toml"
grep -Fxq 'node = "latest"' "$tmp/project/mise.toml"

# Withdraw the managed link while confirmation is open, then approve the
# old preview. pkgupd must abort before applying the now-stale plan.
approval="$tmp/approval"
mkfifo "$approval"
: > "$tmp/output"
( DEV_UPDATES=yes run_pkgupd --mise-only < "$approval" || exit "$?" ) &
update_pid=$!
exec 9> "$approval"
for _ in {1..100}; do
    if grep -Fq '[y/N] ' "$tmp/output"; then break; fi
    sleep 0.05
done
if grep -Fq '[y/N] ' "$tmp/output"; then
    unlink "$mise_fragments/dev.toml"
    printf 'y\n' >&9
fi
exec 9>&-
status=0
wait "$update_pid" || status=$?
test "$status" -eq 1
expect_calls "${mise_preview[@]}"
grep -Fq '確認中に mise の開発用設定が切り替わった' "$tmp/output"

status=0
run_pkgupd --homebrew-only < /dev/null || status=$?
test "$status" -eq 2
test ! -s "$tmp/calls"

# The default response and EOF both decline upgrades.
run_pkgupd <<< $'\n\n\n\n\n\n'
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'mise which nvim'
run_pkgupd < /dev/null
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'mise which nvim'
expect_no_bun_apply_prompt
expect_original_bun_files

# A tool on PATH must match the path selected by mise.
status=0
TEST_MISMATCH_TOOL=uv run_pkgupd < /dev/null || status=$?
test "$status" -eq 1
expect_calls "${mise_preview[@]}" "${apt_preview[@]}" 'mise bin-paths' 'mise which uv'
grep -Fq 'uv did not resolve to the checkout-managed mise tool' "$tmp/output"

# A personal Neovim configuration is kept and no editor command is offered.
printf 'personal Neovim settings\n' > "$tmp/personal-config/nvim/init.lua"
BUN_UPDATE_CHANGES=0 TEST_CONFIG_HOME="$tmp/personal-config" run_pkgupd <<< "$decline_before_bun"$'\ny\ny'
expect_calls "${decline_other_upgrades[@]}" "$bun_update"
grep -Fq 'Lazy と Mason の更新を保留します' "$tmp/output"
grep -Fxq 'personal Neovim settings' "$tmp/personal-config/nvim/init.lua"

# A candidate with no changes skips audit and the apply prompt.
BUN_UPDATE_CHANGES=0 run_pkgupd <<< "$decline_before_bun"$'\ny'
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'mise which nvim' 'nvim -c Lazy check'
expect_no_bun_apply_prompt
expect_original_bun_files

# Declining the audited candidate leaves both managed projects untouched.
run_pkgupd <<< "$decline_before_bun"$'\ny\nn\ny'
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'bun audit' 'mise which nvim' 'nvim -c Lazy check'
grep -Fq '+{"name":"mocked-manifest-change"}' "$tmp/output"
grep -Fq '+mocked-lock-change' "$tmp/output"
grep -Fq '監査済みの変更を保存してLSPに適用しますか？' "$tmp/output"
expect_original_bun_files

# A conflicting live configuration stops before calling Bun.
printf '[install]\nminimumReleaseAge = 86400\n' > "$tmp/custom-bunfig"
cp "$tmp/custom-bunfig" "$live_lsp/bunfig.toml"
status=0
run_pkgupd <<< "$decline_before_bun"$'\ny\ny' || status=$?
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
run_pkgupd <<< "$decline_before_bun"$'\ny' || status=$?
test "$status" -ne 0
expect_calls "${decline_other_upgrades[@]}"
grep -Fq 'node_modules' "$tmp/output"
mv "$live_lsp/node_modules" "$tmp/rejected-node-modules"
expect_original_bun_files

# Audit failures stop before the apply prompt even when more input is available.
status=0
FAIL_AT='bun audit' run_pkgupd <<< "$decline_before_bun"$'\ny\ny' || status=$?
test "$status" -eq 35
expect_calls "${decline_other_upgrades[@]}" "$bun_update" 'bun audit'
expect_no_bun_apply_prompt
expect_original_bun_files

# Approve the displayed upgrades and audited Bun candidate.
run_pkgupd <<< $'Y\ny\ny\ny\ny\ny\ny'
expect_calls "${mise_preview[@]}" "$mise_apply" \
    "${apt_preview[@]}" 'sudo apt-get install --only-upgrade --no-remove -- git=2.0' \
    "${mise_env[@]}" "$uv_preview" 'uv tool upgrade --no-build --exclude-newer 7 days pre-commit' \
    "$bun_update" 'bun audit' 'bun install --frozen-lockfile --ignore-scripts' \
    'mise which nvim' 'nvim -c Lazy check' 'nvim -c MasonUpdate -c Mason'
grep -Fq '2.0' "$tmp/output"
grep -Fxq '{"name":"mocked-manifest-change"}' "$bun_project/package.json"
grep -Fxq 'mocked-lock-change' "$bun_project/bun.lock"
cmp "$root/packages/bun-lsp/bunfig.toml" "$bun_project/bunfig.toml"

# On a brew-free host, mock Darwin and exercise both Cask ownership cases.
TEST_OS=Darwin MISE_UPDATES=no \
    CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"homebrew","installed_version":"0.1"}]}}' \
    run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json'
test "$(grep -Fc '[y/N]' "$tmp/output" || true)" -eq 0

TEST_OS=Darwin MISE_UPDATES=no \
    CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"mise","installed_version":"0.1"}]}}' \
    CASK_UPDATE='install cask rio/0.2' run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
    'mise bootstrap packages status --json' \
    'mise bootstrap packages upgrade --yes brew-cask:rio'
grep -Fq '0.1' "$tmp/output"
grep -Fq '0.2' "$tmp/output"

# A Cask candidate changed while confirmation was open. Do not apply it.
status=0
TEST_OS=Darwin MISE_UPDATES=no \
    CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"mise","installed_version":"0.1"}]}}' \
    CASK_UPDATE='install cask rio/0.2' CASK_RECHECK='install cask rio/0.3' run_pkgupd --mise-only <<< y || status=$?
test "$status" -eq 1
expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio'
grep -Fq '更新計画が変わった' "$tmp/output"

# Exercise the setup Cask stage with the same fake command runner. Installed
# files in the user's test home remain intact on Darwin and on failed status.
mkdir -p "$tmp/home/Applications/rio.app"
printf 'personal app\n' > "$tmp/home/Applications/rio.app/sentinel"
setup_casks() {
    # The child Bash expands its own positional argument.
    # shellcheck disable=SC2016
    TEST_OS=Darwin run_fixture bash -euc 'source "$1/scripts/lib/dotfiles.sh"; install_dotfiles_casks "$1"' _ "$checkout"
}
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"missing"},{"package":"font-udev-gothic-nf","state":"missing"}]}}' \
    setup_casks
expect_calls 'mise bootstrap packages status --json' \
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:font-udev-gothic-nf'
grep -Fxq 'personal app' "$tmp/home/Applications/rio.app/sentinel"

status=0
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"error","reason":"mocked API failure"}]}}' \
    setup_casks || status=$?
test "$status" -ne 0
expect_calls 'mise bootstrap packages status --json'
grep -Fq 'mocked API failure' "$tmp/output"

# Homebrew can remain on PATH. Setup installs just the unclaimed target.
ln -s manager "$tmp/bin/brew"
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"homebrew","installed_version":"0.1"},{"package":"font-udev-gothic-nf","state":"missing"}]}}' \
    setup_casks
expect_calls 'mise bootstrap packages status --json' \
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:font-udev-gothic-nf'

# An Intel Homebrew receipt may not be visible to mise. Protect that Cask
# even when mise says it is missing and brew has been removed from PATH.
unlink "$tmp/bin/brew"
mv "$tmp/home/Applications/rio.app" "$tmp/personal-rio.app"
intel_rio="$tmp/macos/usr/local/Caskroom/rio"
mkdir -p "$intel_rio"
printf 'Intel receipt
' > "$intel_rio/receipt"
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"missing"},{"package":"font-udev-gothic-nf","state":"missing"}]}}' \
    setup_casks
expect_calls 'mise bootstrap packages status --json' \
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:font-udev-gothic-nf'
grep -Fxq 'Intel receipt' "$intel_rio/receipt"
mv "$intel_rio" "$tmp/intel-rio"

# An unmanaged font protects that target while the unclaimed Rio can install.
mkdir -p "$tmp/home/Library/Fonts"
font="$tmp/home/Library/Fonts/UDEVGothicNFLG-Regular.ttf"
printf 'personal font\n' > "$font"
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"missing"},{"package":"font-udev-gothic-nf","state":"missing"}]}}' \
    setup_casks
expect_calls 'mise bootstrap packages status --json' \
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:rio'
grep -Fxq 'personal font' "$font"
mv "$font" "$tmp/personal-font"

# Without either receipt or existing artifacts, both can still be installed.
CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"missing"},{"package":"font-udev-gothic-nf","state":"missing"}]}}' \
    setup_casks
expect_calls 'mise bootstrap packages status --json' \
    'mise bootstrap packages apply --manager brew-cask --yes brew-cask:rio brew-cask:font-udev-gothic-nf'

# When both managers are present, only the mise-owned target is updated.
ln -s manager "$tmp/bin/brew"
mixed_status='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"mise","installed_version":"0.1"},{"package":"font-udev-gothic-nf","state":"installed","managed_by":"homebrew","installed_version":"2.0"}]}}'
TEST_OS=Darwin MISE_UPDATES=no CASK_STATUS="$mixed_status" CASK_UPDATE='install cask rio/0.2' \
    run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
    'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
    'mise bootstrap packages status --json' \
    'mise bootstrap packages upgrade --yes brew-cask:rio'

# An installed Cask without a recognized owner must not be updated.
TEST_OS=Darwin MISE_UPDATES=no \
    CASK_STATUS='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","installed_version":"0.1"}]}}' \
    run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json'
test "$(grep -Fc '[y/N]' "$tmp/output" || true)" -eq 0

# A receipt or owner change after confirmation must not permit an update.
for conflict in ownership receipt; do
    recheck="$mixed_status"
    receipt=''
    if [ "$conflict" = ownership ]; then
        recheck='{"brew-cask":{"available":true,"packages":[{"package":"rio","state":"installed","managed_by":"homebrew","installed_version":"0.1"}]}}'
    else
        receipt='/opt/homebrew/Caskroom/rio/.metadata'
    fi
    status=0
    TEST_OS=Darwin MISE_UPDATES=no CASK_STATUS="$mixed_status" CASK_UPDATE='install cask rio/0.2' \
        CASK_STATUS_RECHECK="$recheck" CASK_COMPETE_RECHECK="$receipt" \
        run_pkgupd --mise-only <<< y || status=$?
    test "$status" -ne 0
    expect_calls "${mise_preview[@]}" 'mise bootstrap packages status --json' \
        'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
        'mise bootstrap packages upgrade --dry-run brew-cask:rio' \
        'mise bootstrap packages status --json'
done
unlink "$tmp/bin/brew"

MISE_UPDATES=no run_pkgupd --mise-only <<< y
expect_calls "${mise_preview[@]}"
test "$(grep -Fc '[y/N]' "$tmp/output" || true)" -eq 0

# Failures propagate and prevent later operations.
status=0
FAIL_AT='mise outdated --json' run_pkgupd <<< y || status=$?
test "$status" -eq 35
expect_calls "${mise_preview[@]}"
status=0
FAIL_AT='sudo apt-get update' run_pkgupd < /dev/null || status=$?
test "$status" -eq 35
expect_calls "${mise_preview[@]}" 'sudo apt-get update'

echo 'pkgupd scopes updates, confirms the displayed candidates, and propagates failures.'
