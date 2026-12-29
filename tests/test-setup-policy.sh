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
cp "$source_root/tests/fixtures/mise-dot-apply.sh" "$tmp/mise-dot-apply"
chmod +x "$tmp/mise-dot-apply"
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
case "$1" in
    dot) exec "$TEST_MISE_DOT" "$@" ;;
esac
if [ "$*" = 'bootstrap --only task' ]; then
    test "$MISE_GLOBAL_CONFIG_FILE" -ef "$FIXTURE_ROOT/scripts/bootstrap.toml"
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
        TEST_MISE_TASK_STATUS="${MISE_TASK_STATUS:-0}" TEST_MISE_DOT="$tmp/mise-dot-apply" \
        DOTFILES_TEST_CHECKOUT="$root" DOTFILES_TEST_LINKS="$source_root/tests/fixtures/dotfile-links.txt" \
        MANAGED_BIN="$tmp/managed-bin" TEST_MISE_CALLS="$tmp/mise-calls" \
        TEST_MISMATCH_TOOL="${TEST_MISMATCH_TOOL:-}" \
        UV_INSTALL_CALLS="$tmp/uv-install-calls" PRE_COMMIT_FIXTURE="$tmp/pre-commit" \
        PYTHON_INSTALL_STATUS="${PYTHON_INSTALL_STATUS:-0}" TOOL_INSTALL_STATUS="${TOOL_INSTALL_STATUS:-0}" \
        OSV_SCANNER_VERSION_STATUS="${OSV_SCANNER_VERSION_STATUS:-0}" \
        "${SETUP_TEST_CHECKOUT:-$root}/setup.sh" "$@" > "$tmp/setup.log" 2>&1
)

run_uninstall() (
    cd "$tmp/project"
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" \
        XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/unmanaged" \
        XDG_STATE_HOME="$tmp/state" WSL_CONFIG_DEST="$tmp/.wslconfig" DOTFILES_TEST_WSL=1 \
        "${SETUP_TEST_CHECKOUT:-$root}/uninstall.sh" > "$tmp/setup.log" 2>&1
)

# A stale dotfile mapping must stop setup before even a requested force replacement.
cp "$root/dotfiles.toml" "$tmp/generated-dotfiles.toml"
sed 's|^"~/\.zshrc" = "config/zsh/\.zshrc"$|"~/.zshrc" = "config/zsh/.zshenv"|' \
    "$tmp/generated-dotfiles.toml" > "$root/dotfiles.toml"
grep -Fxq '"~/.zshrc" = "config/zsh/.zshenv"' "$root/dotfiles.toml"
backup_dir="$tmp/home/.zshrc.backup-existing"
mkdir "$backup_dir"
printf 'previous shell settings\n' > "$backup_dir/original"
printf 'personal shell settings\n' > "$tmp/home/.zshrc"
status=0
TEST_MISSING_APT_PACKAGE=git run_setup --force || status=$?
test "$status" -eq 1
grep -Fq 'dotfiles.toml is missing or out of date' "$tmp/setup.log"
grep -Fq 'bash scripts/generate-mise.sh dotfiles > dotfiles.toml' "$tmp/setup.log"
test ! -e "$tmp/apt-calls"
test ! -e "$tmp/mise-calls"
test ! -e "$tmp/unmanaged"
test ! -L "$tmp/home/.zshrc"
cmp "$tmp/home/.zshrc" <(printf 'personal shell settings\n')
cmp "$backup_dir/original" <(printf 'previous shell settings\n')
test "$(find "$tmp/home" -name '*.backup-*' -print)" = "$backup_dir"
mv "$tmp/generated-dotfiles.toml" "$root/dotfiles.toml"
unlink "$tmp/home/.zshrc"
unlink "$backup_dir/original"
rmdir "$backup_dir"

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

# A missing APT package is installed without general upgrades or removals.
status=0
TEST_MISSING_APT_PACKAGE=git MISE_INSTALL_STATUS=35 run_setup --force || status=$?
test "$status" -eq 35
printf 'update\ninstall -y --no-upgrade --no-remove -- git\n' > "$tmp/wanted-apt"
cmp "$tmp/wanted-apt" "$tmp/apt-calls"
grep -Fq 'Installing mise tools failed.' "$tmp/setup.log"
test ! -L "$tmp/home/.zshrc"
test ! -e "$tmp/data/dotfiles-lsp"
: > "$tmp/apt-calls"

# PATH fallbacks must never run when mise specifies a different executable.
status=0
TEST_MISMATCH_TOOL=bun run_setup || status=$?
test "$status" -eq 1
grep -Fq 'bun did not resolve to the checkout-managed mise tool' "$tmp/setup.log"
test ! -e "$tmp/data/dotfiles-lsp"
test ! -L "$tmp/home/.zshrc"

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

# Personal mise configuration survives setup without --force.
mkdir -p "$tmp/unmanaged/mise"
if [ -L "$tmp/unmanaged/mise/config.toml" ]; then
    unlink "$tmp/unmanaged/mise/config.toml"
fi
printf '[tools]\nnode = "22"\n' > "$tmp/unmanaged/mise/config.toml"
cp "$tmp/unmanaged/mise/config.toml" "$tmp/personal-mise.toml"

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
grep -Fq 'mise configuration not linked' "$tmp/setup.log"
cmp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
grep -qx 'old manifest' "$lsp/package.json"
grep -qx 'old lock' "$lsp/bun.lock"
test ! -e "$tmp/home/.codex"
test ! -L "$tmp/home/.codex"
test ! -L "$tmp/unmanaged/mise/config.toml"
cmp "$tmp/personal-mise.toml" "$tmp/unmanaged/mise/config.toml"
test ! -s "$tmp/apt-calls"
test ! -e "$tmp/home/brew-calls"

status=0
run_setup --force || status=$?
test "$status" -eq 41
test "$tmp/unmanaged/mise/config.toml" -ef "$root/config/mise/config.toml"
cmp "$tmp/personal-mise.toml" "$tmp/unmanaged/mise"/config.toml.backup-*/original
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
    test -z "$(find "$mise_fragments" -name 'local.toml.backup-*' -print)"
    test ! -e "$tmp/home/copilot-calls"
}

check_successful_setup() {
    test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
    test ! -L "$codex_home/config.toml"
    grep -qx 'personal config' "$codex_home/config.toml"
    test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
    test -z "$(find "$codex_home" -mindepth 1 -maxdepth 1 ! -name config.toml ! -name AGENTS.md -print)"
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

# Uninstall recognizes links created by older setups via a checkout alias,
# removes the managed dev link, and preserves a personal replacement.
unlink "$tmp/home/.zshrc"
ln -s "$tmp/checkout-alias/config/zsh/.zshrc" "$tmp/home/.zshrc"
SETUP_TEST_CHECKOUT="$tmp/checkout-alias" run_uninstall
test ! -L "$tmp/home/.zshrc"
test ! -e "$tmp/home/.zshrc"
test ! -L "$dev_link"
test ! -e "$dev_link"
test -f "$root/config/mise/dev.toml"
check_local_mise_config
printf '[tools]\nnode = "22"\n' > "$tmp/personal-dev.toml"
cp "$tmp/personal-dev.toml" "$dev_link"
run_uninstall
cmp "$tmp/personal-dev.toml" "$dev_link"
check_local_mise_config

# Ordinary --force leaves a conflict alone. Explicit --dev rejects it unless
# --force was also supplied, in which case the original is backed up.
: > "$tmp/home/mise-install-profiles"
SETUP_TEST_CODEX_HOME="$codex_home" run_setup --force
test "$(cat "$tmp/home/mise-install-profiles")" = common
cmp "$tmp/personal-dev.toml" "$dev_link"
check_successful_setup
: > "$tmp/home/mise-install-profiles"
status=0
run_setup --dev || status=$?
test "$status" -ne 0
grep -Fq "$dev_link" "$tmp/setup.log"
cmp "$tmp/personal-dev.toml" "$dev_link"
test ! -s "$tmp/home/mise-install-profiles"
check_local_mise_config
SETUP_TEST_CODEX_HOME="$codex_home" run_setup --force --dev
test "$(readlink "$dev_link")" = "$root/config/mise/dev.toml"
cmp "$tmp/personal-dev.toml" "$mise_fragments"/dev.toml.backup-*/original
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
test "$(find "$tmp/unmanaged/mise" -name 'config.toml.backup-*' | wc -l | tr -d ' ')" -eq 1
test ! -s "$tmp/apt-calls"
test ! -e "$tmp/home/brew-calls"
