#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"

cat > "$tmp/bin/brew" <<'BREW'
#!/bin/bash
set -eu
test -z "${GITHUB_TOKEN+x}${GH_TOKEN+x}"
if [ "$1" = shellenv ]; then
    test "$2" = bash
    exit 0
fi
test "$HOMEBREW_NO_INSTALL_CLEANUP" = 1
test "$HOMEBREW_NO_AUTOREMOVE" = 1
test -z "${HOMEBREW_BUNDLE_INSTALL_CLEANUP:-}${HOMEBREW_BUNDLE_FORCE_INSTALL_CLEANUP:-}"
test "$#" -eq 4
test "$*" = "bundle install --no-upgrade --file=$FIXTURE_ROOT/Brewfile"
exit "$BUNDLE_STATUS"
BREW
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
APT
cat > "$tmp/bin/bun" <<'BUN'
#!/bin/bash
set -eu
test "$PWD" = "$XDG_DATA_HOME/dotfiles-lsp"
test "$*" = 'install --frozen-lockfile --ignore-scripts'
exit 41
BUN
printf '#!/bin/sh\nprintf "Linux\\n"\n' > "$tmp/bin/uname"
chmod +x "$tmp/bin/"*

run_setup() {
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" FIXTURE_ROOT="$root" \
        XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/unmanaged" WSL_CONFIG_DEST="$tmp/.wslconfig" DOTFILES_TEST_WSL=1 \
        XDG_STATE_HOME="$tmp/state" CODEX_HOME="${SETUP_TEST_CODEX_HOME:-}" \
        GITHUB_TOKEN=test GH_TOKEN=test APT_CALLS="$tmp/apt-calls" BUNDLE_STATUS="$BUNDLE_STATUS" \
        UV_INSTALL_CALLS="$tmp/uv-install-calls" PRE_COMMIT_FIXTURE="$tmp/pre-commit" \
        PYTHON_INSTALL_STATUS="${PYTHON_INSTALL_STATUS:-0}" TOOL_INSTALL_STATUS="${TOOL_INSTALL_STATUS:-0}" \
        HOMEBREW_BUNDLE_INSTALL_CLEANUP=1 HOMEBREW_BUNDLE_FORCE_INSTALL_CLEANUP=1 \
        "$root/setup.sh" "$@" > "$tmp/setup.log" 2>&1
}

# A failed package step must abort before deploying configuration or running installers.
status=0
BUNDLE_STATUS=35 run_setup --force || status=$?
test "$status" -eq 35
apt_packages=$(awk 'NF && $1 !~ /^#/ {printf "%s%s", sep, $0; sep=" "}' "$root/packages/apt.txt")
printf 'update\ninstall -y --no-upgrade --no-remove -- %s\n' "$apt_packages" > "$tmp/wanted-apt"
cmp "$tmp/wanted-apt" "$tmp/apt-calls"
grep -Fq 'Installing Homebrew packages failed.' "$tmp/setup.log"
test -z "$(find "$tmp/home" -mindepth 1 -print -quit)"

# Preserve custom Bun settings and the old manifest until the user requests a backup.
lsp="$tmp/data/dotfiles-lsp"
mkdir -p "$lsp"
printf '[install]\nminimumReleaseAge = 86400\n' > "$tmp/custom-bunfig"
cp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
printf 'old manifest\n' > "$lsp/package.json"
printf 'old lock\n' > "$lsp/bun.lock"
status=0
BUNDLE_STATUS=0 run_setup || status=$?
test "$status" -eq 1
grep -Fq 'bunfig.toml' "$tmp/setup.log"
cmp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
grep -qx 'old manifest' "$lsp/package.json"
grep -qx 'old lock' "$lsp/bun.lock"
test ! -e "$tmp/home/.codex"
test ! -L "$tmp/home/.codex"

status=0
BUNDLE_STATUS=0 run_setup --force || status=$?
test "$status" -eq 41
cmp "$tmp/custom-bunfig" "$lsp"/bunfig.toml.backup-*/original
for file in bunfig.toml package.json bun.lock; do
    cmp "$root/packages/bun-lsp/$file" "$lsp/$file"
done
test ! -e "$tmp/home/.codex"
test ! -L "$tmp/home/.codex"
echo 'Package setup limits updates, scopes credentials, and stops before deployment on failure.'

# A temporary PATH entry must never become the interpreter for permanent hooks.
mkdir -p "$tmp/home/bin"
cat > "$tmp/bin/uv" <<'UV'
#!/bin/bash
set -eu
case "$*" in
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
for executable in bun zsh herdr; do
    printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/$executable"
done
printf '#!/bin/sh\nexit 43\n' > "$tmp/bin/pre-commit"
cat > "$tmp/pre-commit" <<'HOOK'
#!/bin/sh
echo "$*" > "$HOME/installed-hooks"
HOOK
chmod +x "$tmp/bin/"* "$tmp/pre-commit"
ln -s "$tmp/bin/pre-commit" "$tmp/home/bin/pre-commit"
status=0
BUNDLE_STATUS=0 run_setup || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/setup.log"
test "$tmp/home/bin/pre-commit" -ef "$tmp/bin/pre-commit"
test ! -e "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"
unlink "$tmp/home/bin/pre-commit"

# Failed Python or tool installation stops before creating hooks.
status=0
BUNDLE_STATUS=0 PYTHON_INSTALL_STATUS=44 run_setup || status=$?
test "$status" -eq 44
grep -Fq 'Installing pre-commit hooks failed.' "$tmp/setup.log"
printf 'python install\n' > "$tmp/wanted-uv-calls"
cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"

: > "$tmp/uv-install-calls"
status=0
BUNDLE_STATUS=0 TOOL_INSTALL_STATUS=45 run_setup || status=$?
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
for option in '' --force; do
    BUNDLE_STATUS=0 SETUP_TEST_CODEX_HOME="$codex_home" run_setup ${option:+"$option"}
    test "$tmp/home/.zshrc" -ef "$root/config/zsh/.zshrc"
    test ! -L "$codex_home/config.toml"
    grep -qx 'personal config' "$codex_home/config.toml"
    test "$(readlink "$codex_home/AGENTS.md")" = "$legacy_codex_link"
    test -z "$(find "$codex_home" -mindepth 1 -maxdepth 1 ! -name config.toml ! -name AGENTS.md -print)"
    grep -Fxq 'install --hook-type pre-commit --hook-type commit-msg --install-hooks' "$tmp/home/installed-hooks"
    cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
    unlink "$tmp/home/installed-hooks"
done

# A missing launcher must not trigger a reinstall over an existing tool.
unlink "$tmp/home/bin/pre-commit"
status=0
BUNDLE_STATUS=0 run_setup || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/setup.log"
cmp "$tmp/wanted-uv-calls" "$tmp/uv-install-calls"
test ! -e "$tmp/home/installed-hooks"
