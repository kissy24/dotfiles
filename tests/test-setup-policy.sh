#!/bin/bash
set -Eeuo pipefail

source_root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'cat "$tmp/setup.log" >&2' ERR
root="$tmp/checkout"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/project" "$tmp/managed-bin" "$root"
cp -R "$source_root/"{setup.sh,uninstall.sh,dotfiles.toml,scripts,config,packages,bin} "$root/"
ln -s "$root" "$tmp/checkout-alias"
printf '[tools]\nnode = "latest"\n[env]\nUNTRUSTED_PROJECT = "yes"\n' > "$tmp/project/mise.toml"

cat > "$tmp/bin/mise" <<'MISE'
#!/bin/bash
set -eu
test -z "${GITHUB_TOKEN+x}${GH_TOKEN+x}"
printf '%s\n' "$*" >> "$TEST_MISE_CALLS"
if [ "$*" = --version ]; then
    echo '2026.12.18 linux-x64 (2026-12-25)'
    exit 0
fi
test "$PWD" = /
test "$MISE_CEILING_PATHS" = /
test "$MISE_CONFIG_DIR" = /dev/null
test "$MISE_SYSTEM_CONFIG_DIR" = /dev/null
environment=common
if [ "$1" = -E ]; then
    test "$2" = dev
    environment=dev
    shift 2
fi
if [ "$1" = dot ]; then
    test "$MISE_GLOBAL_CONFIG_FILE" -ef "$FIXTURE_ROOT/dotfiles.toml"
    test "$MISE_SYSTEM_CONFIG_FILE" = /dev/null/config.toml
    case "$*" in
        'dot apply'|'dot apply --force'|'dot unapply --yes') ;;
        *) exit 99 ;;
    esac
    manage_fixture_link() {
        local dest=$1 src=$2
        if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
            if [ "$operation" = unapply ]; then rm "$dest"; fi
            return 0
        fi
        if [ "$operation" = unapply ]; then return 0; fi
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            if [ "$force" != --force ]; then
                printf 'Dotfile conflict at %s\n' "$dest" >&2
                return 46
            fi
            rm "$dest"
        fi
        mkdir -p "$(dirname "$dest")"
        ln -s "$src" "$dest"
    }
    operation=$2
    force=${3:-}
    manage_fixture_link "$HOME/.zshrc" "$FIXTURE_ROOT/config/zsh/.zshrc"
    manage_fixture_link "$XDG_CONFIG_HOME/mise/config.toml" "$FIXTURE_ROOT/config/mise/config.toml"
    if [ "$environment" = dev ]; then
        manage_fixture_link "$XDG_CONFIG_HOME/mise/conf.d/dev.toml" "$FIXTURE_ROOT/config/mise/dev.toml"
    fi
    exit 0
fi
if [ "$*" = 'bootstrap --only task' ]; then
    test "$environment" = common
    test "$MISE_GLOBAL_CONFIG_FILE" -ef "$FIXTURE_ROOT/dotfiles.toml"
    test "$MISE_SYSTEM_CONFIG_FILE" = /dev/null/config.toml
    test "$DOTFILES_BOOTSTRAP_SCRIPT" -ef "$FIXTURE_ROOT/scripts/bootstrap.sh"
    test "${TEST_MISE_TASK_STATUS}" -eq 0 || exit "$TEST_MISE_TASK_STATUS"
    cd "$HOME"
    exec /bin/bash "$DOTFILES_BOOTSTRAP_SCRIPT" "$DOTFILES_BOOTSTRAP_FORCE"
fi
test "$MISE_GLOBAL_CONFIG_FILE" -ef "$FIXTURE_ROOT/config/mise/config.toml"
case "$1" in
    bootstrap)
        test "$*" = 'bootstrap --only tools'
        profile=common
        if [ "${MISE_SYSTEM_CONFIG_FILE:-}" -ef "$FIXTURE_ROOT/config/mise/dev.toml" ]; then
            profile=dev
        fi
        if [ -f "$MISE_SYSTEM_CONFIG_FILE" ] && grep -iq copilot "$MISE_SYSTEM_CONFIG_FILE"; then
            exit 97
        fi
        printf '%s\n' "$profile" >> "$HOME/mise-install-profiles"
        exit "$TEST_MISE_INSTALL_STATUS" ;;
    bin-paths) printf '%s\n' "$MANAGED_BIN" ;;
    which)
        if [ "$2" = "$TEST_MISMATCH_TOOL" ]; then
            printf '%s/different-tool\n' "$MANAGED_BIN"
        else
            printf '%s/%s\n' "$MANAGED_BIN" "$2"
        fi ;;
    *) exit 99 ;;
esac
MISE
cat > "$tmp/bin/dpkg-query" <<'DPKG'
#!/bin/bash
set -eu
if [ "${!#}" = "$TEST_MISSING_APT_PACKAGE" ]; then
    exit 1
fi
printf 'install ok installed'
DPKG
cat > "$tmp/bin/sudo" <<'SUDO'
#!/bin/bash
set -eu
test -z "${GITHUB_TOKEN+x}${GH_TOKEN+x}"
exec "$@"
SUDO
cat > "$tmp/bin/apt-get" <<'APT'
#!/bin/bash
set -eu
printf '%s\n' "$*" >> "$APT_CALLS"
exit "$APT_STATUS"
APT
cat > "$tmp/managed-bin/bun" <<'BUN'
#!/bin/bash
set -eu
if [ "$*" = --version ]; then exit 0; fi
test "$PWD" = "$XDG_DATA_HOME/dotfiles-lsp"
test "$*" = 'install --frozen-lockfile --ignore-scripts'
exit 41
BUN
cat > "$tmp/bin/uname" <<'UNAME'
#!/bin/sh
case "$*" in
    -s) echo Linux ;;
    -m) echo x86_64 ;;
    -sm) echo 'Linux x86_64' ;;
    *) exit 99 ;;
esac
UNAME
printf '#!/bin/sh\necho 1000\n' > "$tmp/bin/id"
for executable in lazygit rg gh herdr zoxide fzf nvim uv; do
    printf '#!/bin/sh\n[ "$*" = --version ]\n' > "$tmp/managed-bin/$executable"
done
cat > "$tmp/managed-bin/osv-scanner" <<'OSV'
#!/bin/sh
set -eu
[ "$#" -eq 1 ]
[ "$1" = --version ]
printf '%s\n' "$1" >> "$HOME/osv-scanner-calls"
exit "$OSV_SCANNER_VERSION_STATUS"
OSV
cat > "$tmp/managed-bin/copilot" <<'COPILOT'
#!/bin/sh
echo called >> "$HOME/copilot-calls"
exit 97
COPILOT
cat > "$tmp/bin/osv-scanner" <<'OSV'
#!/bin/sh
echo called >> "$HOME/legacy-osv-scanner-calls"
exit 0
OSV
printf '#!/bin/sh\n[ "$*" = version ]\n' > "$tmp/managed-bin/go"
chmod +x "$tmp/bin/"* "$tmp/managed-bin/"*
cp "$tmp/managed-bin/bun" "$tmp/managed-bin/different-tool"

run_setup() (
    cd "$tmp/project"
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" FIXTURE_ROOT="$root" \
        XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/unmanaged" WSL_CONFIG_DEST="$tmp/.wslconfig" DOTFILES_TEST_WSL=1 \
        XDG_STATE_HOME="$tmp/state" CODEX_HOME="${SETUP_TEST_CODEX_HOME:-}" \
        GITHUB_TOKEN=test GH_TOKEN=test APT_CALLS="$tmp/apt-calls" APT_STATUS="${APT_STATUS:-0}" \
        TEST_MISSING_APT_PACKAGE="${TEST_MISSING_APT_PACKAGE:-}" \
        MISE_GLOBAL_CONFIG_FILE="$tmp/project/mise.toml" MISE_CONFIG_DIR="$tmp/unmanaged/mise" \
        MISE_SYSTEM_CONFIG_FILE="$tmp/unmanaged/mise/conf.d/local.toml" \
        TEST_MISE_INSTALL_STATUS="${MISE_INSTALL_STATUS:-0}" \
        TEST_MISE_TASK_STATUS="${MISE_TASK_STATUS:-0}" \
        MANAGED_BIN="$tmp/managed-bin" TEST_MISE_CALLS="$tmp/mise-calls" \
        TEST_MISMATCH_TOOL="${TEST_MISMATCH_TOOL:-}" \
        UV_INSTALL_CALLS="$tmp/uv-install-calls" PRE_COMMIT_FIXTURE="$tmp/pre-commit" \
        PYTHON_INSTALL_STATUS="${PYTHON_INSTALL_STATUS:-0}" TOOL_INSTALL_STATUS="${TOOL_INSTALL_STATUS:-0}" \
        OSV_SCANNER_VERSION_STATUS="${OSV_SCANNER_VERSION_STATUS:-0}" \
        "${SETUP_TEST_CHECKOUT:-$root}/setup.sh" "$@" > "$tmp/setup.log" 2>&1
)

run_uninstall() (
    cd "$tmp/project"
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" FIXTURE_ROOT="$root" TEST_MISE_CALLS="$tmp/mise-calls" \
        XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/unmanaged" \
        XDG_STATE_HOME="$tmp/state" WSL_CONFIG_DEST="$tmp/.wslconfig" DOTFILES_TEST_WSL=1 \
        CODEX_HOME="${SETUP_TEST_CODEX_HOME:-}" GITHUB_TOKEN=test GH_TOKEN=test \
        "${SETUP_TEST_CHECKOUT:-$root}/uninstall.sh" "$@" > "$tmp/setup.log" 2>&1
)

# A tampered initial download must never be published or executed.
mv "$tmp/bin/mise" "$tmp/mise-fixture"
cat > "$tmp/bin/curl" <<'CURL'
#!/bin/bash
set -eu
while [ "$#" -gt 0 ]; do
    case "$1" in
        --output) destination=$2; shift ;;
        https://github.com/jdx/mise/releases/download/*-linux-x64) official=1 ;;
    esac
    shift
done
test "${official:-0}" -eq 1
cat > "$destination" <<'PAYLOAD'
#!/bin/sh
touch "$HOME/unverified-mise-executed"
PAYLOAD
CURL
chmod +x "$tmp/bin/curl"
status=0
run_setup || status=$?
test "$status" -ne 0
grep -Fq 'mise download SHA-256 mismatch' "$tmp/setup.log"
test ! -e "$tmp/home/.local/bin/mise"
test ! -e "$tmp/home/unverified-mise-executed"
test -z "$(find "$tmp/home/.local/bin" -mindepth 1 -print)"
test ! -L "$tmp/home/.zshrc"
mv "$tmp/mise-fixture" "$tmp/bin/mise"
unlink "$tmp/bin/curl"

# A failed APT step aborts before mise or unrelated configuration links.
status=0
TEST_MISSING_APT_PACKAGE=git APT_STATUS=34 run_setup --force || status=$?
test "$status" -eq 34
grep -Fxq update "$tmp/apt-calls"
test ! -e "$tmp/mise-calls"
test ! -L "$tmp/home/.zshrc"
: > "$tmp/apt-calls"

# A dotfile conflict keeps the file and aborts before tools or post-setup work.
printf 'personal shell settings\n' > "$tmp/home/.zshrc"
status=0
run_setup || status=$?
test "$status" -eq 46
grep -Fq 'Deploying configuration links failed.' "$tmp/setup.log"
cmp "$tmp/home/.zshrc" <(printf 'personal shell settings\n')
if grep -Fq 'bootstrap --only' "$tmp/mise-calls"; then exit 1; fi
test ! -e "$tmp/.wslconfig"

# A missing APT package is installed without general upgrades or removals.
status=0
TEST_MISSING_APT_PACKAGE=git MISE_INSTALL_STATUS=35 run_setup --force || status=$?
test "$status" -eq 35
printf 'update\ninstall -y --no-upgrade --no-remove -- git\n' > "$tmp/wanted-apt"
cmp "$tmp/wanted-apt" "$tmp/apt-calls"
grep -Fq 'Installing mise tools failed.' "$tmp/setup.log"
test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
test ! -e "$tmp/data/dotfiles-lsp"
: > "$tmp/apt-calls"

# PATH fallbacks must never run when mise specifies a different executable.
status=0
TEST_MISMATCH_TOOL=bun run_setup || status=$?
test "$status" -eq 1
grep -Fq 'bun did not resolve to the checkout-managed mise tool' "$tmp/setup.log"
test ! -e "$tmp/data/dotfiles-lsp"
test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"

# A failed task launch stops after dotfile deployment and before post-setup work.
status=0
MISE_TASK_STATUS=47 run_setup || status=$?
test "$status" -eq 47
grep -Fq 'Running the mise bootstrap task failed.' "$tmp/setup.log"
test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
test ! -e "$tmp/.wslconfig"
test ! -e "$tmp/data/dotfiles-lsp"
test ! -e "$tmp/home/.cache/dotfiles"
test ! -e "$tmp/home/installed-hooks"
run_uninstall

# An existing brew on PATH never gets invoked.
cat > "$tmp/bin/brew" <<'BREW'
#!/bin/sh
echo called >> "$HOME/brew-calls"
exit 97
BREW
chmod +x "$tmp/bin/brew"

# A personal global config is also a dotfile conflict without --force.
mkdir -p "$tmp/unmanaged/mise"
mise_config="$tmp/unmanaged/mise/config.toml"
printf '[tools]\nnode = "22"\n' > "$tmp/personal-mise.toml"
cp "$tmp/personal-mise.toml" "$mise_config"
status=0
run_setup || status=$?
test "$status" -eq 46
grep -Fq "$mise_config" "$tmp/setup.log"
test ! -L "$mise_config"
cmp "$tmp/personal-mise.toml" "$mise_config"
unlink "$mise_config"

# Preserve custom Bun settings and the old manifest until the user requests a backup.
lsp="$tmp/data/dotfiles-lsp"
mkdir -p "$lsp"
printf '[install]\nminimumReleaseAge = 86400\n' > "$tmp/custom-bunfig"
cp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
printf 'old manifest\n' > "$lsp/package.json"
printf 'old lock\n' > "$lsp/bun.lock"
status=0
run_setup || status=$?
test "$status" -eq 1
grep -Fq 'bunfig.toml' "$tmp/setup.log"
cmp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
grep -qx 'old manifest' "$lsp/package.json"
grep -qx 'old lock' "$lsp/bun.lock"
test ! -e "$tmp/home/.codex"
test ! -L "$tmp/home/.codex"
test "$mise_config" -ef "$root/config/mise/config.toml"
test ! -s "$tmp/apt-calls"
test ! -e "$tmp/home/brew-calls"

status=0
run_setup --force || status=$?
test "$status" -eq 41
test "$mise_config" -ef "$root/config/mise/config.toml"
cmp "$tmp/custom-bunfig" "$lsp"/bunfig.toml.backup-*/original
for file in bunfig.toml package.json bun.lock; do
    cmp "$root/packages/bun-lsp/$file" "$lsp/$file"
done
test ! -e "$tmp/home/.codex"
test ! -L "$tmp/home/.codex"
echo 'Package setup limits updates, scopes credentials, and stops before deployment on failure.'

# A temporary PATH entry must never become the interpreter for permanent hooks.
mkdir -p "$tmp/home/bin"
cat > "$tmp/managed-bin/uv" <<'UV'
#!/bin/bash
set -eu
case "$*" in
    --version) exit 0 ;;
    'tool dir --bin') echo "$HOME/bin" ;;
    'tool dir') echo "$HOME/tools" ;;
    'generate-shell-completion zsh') exit 0 ;;
    '--no-config python install --no-bin 3.13')
        echo 'python install' >> "$UV_INSTALL_CALLS"
        exit "$PYTHON_INSTALL_STATUS"
        ;;
    '--no-config tool install --no-build --no-python-downloads --managed-python --exclude-newer 7 days --python 3.13 pre-commit')
        test "$#" -eq 11
        echo 'tool install' >> "$UV_INSTALL_CALLS"
        if [ "$TOOL_INSTALL_STATUS" -ne 0 ]; then
            exit "$TOOL_INSTALL_STATUS"
        fi
        mkdir -p "$HOME/tools/pre-commit/bin"
        cp "$PRE_COMMIT_FIXTURE" "$HOME/tools/pre-commit/bin/pre-commit"
        ln -s "$HOME/tools/pre-commit/bin/pre-commit" "$HOME/bin/pre-commit"
        ;;
    *) exit 42 ;;
esac
UV
for executable in bun herdr; do
    printf '#!/bin/sh\nexit 0\n' > "$tmp/managed-bin/$executable"
done
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/zsh"
printf '#!/bin/sh\nexit 43\n' > "$tmp/bin/pre-commit"
cat > "$tmp/pre-commit" <<'HOOK'
#!/bin/sh
echo "$*" > "$HOME/installed-hooks"
HOOK
chmod +x "$tmp/bin/"* "$tmp/managed-bin/"* "$tmp/pre-commit"
ln -s "$tmp/bin/pre-commit" "$tmp/home/bin/pre-commit"
status=0
run_setup || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/setup.log"
test "$tmp/home/bin/pre-commit" -ef "$tmp/bin/pre-commit"
test ! -e "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"
unlink "$tmp/home/bin/pre-commit"

# Failed Python or tool installation stops before creating hooks.
status=0
PYTHON_INSTALL_STATUS=44 run_setup || status=$?
test "$status" -eq 44
grep -Fq 'Installing pre-commit hooks failed.' "$tmp/setup.log"
printf 'python install\n' > "$tmp/wanted-uv-calls"
cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"

: > "$tmp/uv-install-calls"
status=0
TOOL_INSTALL_STATUS=45 run_setup || status=$?
test "$status" -eq 45
grep -Fq 'Installing pre-commit hooks failed.' "$tmp/setup.log"
printf 'tool install\n' >> "$tmp/wanted-uv-calls"
cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"

# The first successful run installs the tool. Later runs reuse it and preserve Codex configuration.
: > "$tmp/uv-install-calls"
codex_home="$tmp/codex"
mkdir -p "$codex_home"
printf 'personal config\n' > "$codex_home/config.toml"
legacy_codex_link="$root/codex/AGENTS.md"
ln -s "$legacy_codex_link" "$codex_home/AGENTS.md"
mise_fragments="$tmp/unmanaged/mise/conf.d"
mkdir -p "$mise_fragments"
dev_link="$mise_fragments/dev.toml"
local_config="$mise_fragments/local.toml"
printf '[tools]\ncopilot = "latest"\n' > "$tmp/personal-local.toml"
cp "$tmp/personal-local.toml" "$local_config"

check_local_mise_config() {
    cmp "$tmp/personal-local.toml" "$local_config"
    test ! -L "$local_config"
    test ! -e "$tmp/home/copilot-calls"
}

check_codex_config() {
    test ! -L "$codex_home/config.toml"
    grep -qx 'personal config' "$codex_home/config.toml"
    test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
    test -z "$(find "$codex_home" -mindepth 1 -maxdepth 1 ! -name config.toml ! -name AGENTS.md -print)"
}

check_successful_setup() {
    test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
    check_codex_config
    grep -Fxq 'install --hook-type pre-commit --hook-type commit-msg --install-hooks' "$tmp/home/installed-hooks"
    cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
    check_local_mise_config
    unlink "$tmp/home/installed-hooks"
}

# Fresh setup, including --force, installs only the common tools.
for option in '' --force; do
    : > "$tmp/home/mise-install-profiles"
    SETUP_TEST_CODEX_HOME="$codex_home" run_setup ${option:+"$option"}
    test ! -e "$dev_link"
    test ! -L "$dev_link"
    test ! -e "$tmp/home/.config/mise/conf.d/dev.toml"
    test "$(cat "$tmp/home/mise-install-profiles")" = common
    test ! -e "$tmp/home/osv-scanner-calls"
    check_successful_setup
done

# A successful opt-in stays active on ordinary runs, with or without --force.
for option in --dev '' --force; do
    : > "$tmp/home/mise-install-profiles"
    : > "$tmp/home/osv-scanner-calls"
    setup_checkout="$root"
    if [ "$option" = --dev ]; then setup_checkout="$tmp/checkout-alias"; fi
    SETUP_TEST_CODEX_HOME="$codex_home" SETUP_TEST_CHECKOUT="$setup_checkout" run_setup ${option:+"$option"}
    test "$(readlink "$dev_link")" = "$root/config/mise/dev.toml"
    test "$(cat "$tmp/home/mise-install-profiles")" = dev
    test "$(cat "$tmp/home/osv-scanner-calls")" = --version
    check_successful_setup
done

# A failing mise scanner must stop setup even when a legacy executable is available.
: > "$tmp/home/osv-scanner-calls"
status=0
OSV_SCANNER_VERSION_STATUS=46 run_setup || status=$?
test "$status" -eq 46
grep -Fq 'Checking installed CLI tools failed.' "$tmp/setup.log"
test "$(cat "$tmp/home/osv-scanner-calls")" = --version
test ! -e "$tmp/home/legacy-osv-scanner-calls"
unlink "$tmp/home/installed-hooks"

# Reject retired options before removing anything. Uninstall removes managed
# links and leaves the personal config and any personal dev replacement alone.
for option in --packages --codex-only; do
    status=0
    run_uninstall "$option" || status=$?
    test "$status" -eq 2
    test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
    test "$dev_link" -ef "$root/config/mise/dev.toml"
done
SETUP_TEST_CODEX_HOME="$codex_home" run_uninstall
test ! -L "$tmp/home/.zshrc"
test ! -e "$tmp/home/.zshrc"
test ! -L "$mise_config"
test ! -e "$mise_config"
test ! -L "$dev_link"
test ! -e "$dev_link"
test -f "$root/config/mise/dev.toml"
check_local_mise_config
check_codex_config
printf '[tools]\nnode = "22"\n' > "$tmp/personal-dev.toml"
cp "$tmp/personal-dev.toml" "$dev_link"
run_uninstall
cmp "$tmp/personal-dev.toml" "$dev_link"
check_local_mise_config

# Only explicit --dev includes the dev destination. Replacing it requires --force.
: > "$tmp/home/mise-install-profiles"
SETUP_TEST_CODEX_HOME="$codex_home" run_setup --force
test "$(cat "$tmp/home/mise-install-profiles")" = common
cmp "$tmp/personal-dev.toml" "$dev_link"
check_successful_setup
: > "$tmp/home/mise-install-profiles"
status=0
run_setup --dev || status=$?
test "$status" -eq 46
grep -Fq "$dev_link" "$tmp/setup.log"
cmp "$tmp/personal-dev.toml" "$dev_link"
test ! -s "$tmp/home/mise-install-profiles"
check_local_mise_config
SETUP_TEST_CODEX_HOME="$codex_home" run_setup --force --dev
test "$(readlink "$dev_link")" = "$root/config/mise/dev.toml"
test "$(cat "$tmp/home/mise-install-profiles")" = dev
check_successful_setup

# A missing launcher must not trigger a reinstall over an existing tool.
unlink "$tmp/home/bin/pre-commit"
status=0
run_setup || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/setup.log"
cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"
test ! -s "$tmp/apt-calls"
test ! -e "$tmp/home/brew-calls"
