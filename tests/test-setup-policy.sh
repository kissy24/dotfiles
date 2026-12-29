#!/bin/bash
set -Eeuo pipefail

source_root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'if [ -f "$tmp/bootstrap.log" ]; then cat "$tmp/bootstrap.log" >&2; fi' ERR
checkout="$tmp/checkout"
mkdir -p "$tmp/bin" "$tmp/home/bin" "$tmp/tmp" "$checkout"
cp -R "$source_root/"{mise.toml,scripts,config,packages} "$checkout/"

cat > "$tmp/bin/mise" <<'MISE'
#!/bin/bash
set -eu
test "$PWD" = /
test -z "${GITHUB_TOKEN+x}${GH_TOKEN+x}"
test "$MISE_GLOBAL_CONFIG_FILE" -ef "$FIXTURE_ROOT/config/mise/config.toml"
test "$MISE_SYSTEM_CONFIG_FILE" -ef "$FIXTURE_ROOT/mise.toml"
test "$MISE_CONFIG_DIR" = /dev/null
test -z "${MISE_ENV+x}"
test "$1" = which
if [ "$2" = "$TEST_MISMATCH_TOOL" ]; then
    printf '%s/different-tool\n' "$MOCK_BIN"
else
    printf '%s/%s\n' "$MOCK_BIN" "$2"
fi
MISE
cat > "$tmp/bin/bun" <<'BUN'
#!/bin/bash
set -eu
test "$PWD" = "$XDG_DATA_HOME/dotfiles-lsp"
test "$*" = 'install --frozen-lockfile --ignore-scripts'
for file in bunfig.toml package.json bun.lock; do
    cmp "$FIXTURE_ROOT/packages/bun-lsp/$file" "$file"
done
grep -Fxq 'minimumReleaseAge = 604800' bunfig.toml
exit "$BUN_INSTALL_STATUS"
BUN
cat > "$tmp/bin/uv" <<'UV'
#!/bin/bash
set -eu
case "$*" in
    'tool dir --bin') echo "$HOME/bin" ;;
    'tool dir') echo "$HOME/tools" ;;
    'generate-shell-completion zsh') echo 'uv completion fixture' ;;
    '--no-config python install --no-bin 3.13')
        echo 'python install' >> "$UV_INSTALL_CALLS"
        exit "$PYTHON_INSTALL_STATUS"
        ;;
    '--no-config tool install --no-build --no-python-downloads --managed-python --exclude-newer 7 days --python 3.13 pre-commit')
        test "$#" -eq 11
        echo 'tool install' >> "$UV_INSTALL_CALLS"
        if [ "$TOOL_INSTALL_STATUS" -ne 0 ]; then exit "$TOOL_INSTALL_STATUS"; fi
        mkdir -p "$HOME/tools/pre-commit/bin"
        cp "$PRE_COMMIT_FIXTURE" "$HOME/tools/pre-commit/bin/pre-commit"
        ln -s "$HOME/tools/pre-commit/bin/pre-commit" "$HOME/bin/pre-commit"
        ;;
    *) exit 42 ;;
esac
UV
cat > "$tmp/bin/herdr" <<'HERDR'
#!/bin/sh
[ "$*" = 'completion zsh' ] && echo 'herdr completion fixture'
HERDR
for executable in nvim zsh; do
    printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/$executable"
done
printf '#!/bin/sh\nexit 43\n' > "$tmp/bin/pre-commit"
cat > "$tmp/pre-commit" <<'HOOK'
#!/bin/bash
set -eu
test "$PWD" = "$FIXTURE_ROOT"
test -z "${GIT_DIR+x}${GIT_WORK_TREE+x}${GIT_INDEX_FILE+x}"
printf '%s\n' "$*" >> "$HOME/hook-calls"
exit "$HOOK_STATUS"
HOOK
chmod +x "$tmp/bin/"* "$tmp/pre-commit"

run_bootstrap_task() (
    cd "$checkout"
    env -i PATH="$tmp/bin:/usr/bin:/bin" HOME="$tmp/home" TMPDIR="$tmp/tmp" \
        XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" \
        XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/state" \
        DOTFILES_TEST_WSL=1 WSL_CONFIG_DEST="$tmp/.wslconfig" \
        FIXTURE_ROOT="$checkout" MOCK_BIN="$tmp/bin" TEST_MISMATCH_TOOL="${TEST_MISMATCH_TOOL:-}" \
        GITHUB_TOKEN=test GH_TOKEN=test GIT_DIR="$tmp/foreign-git" MISE_ENV=dev \
        BUN_INSTALL_STATUS="${BUN_INSTALL_STATUS:-0}" \
        UV_INSTALL_CALLS="$tmp/uv-install-calls" PRE_COMMIT_FIXTURE="$tmp/pre-commit" \
        PYTHON_INSTALL_STATUS="${PYTHON_INSTALL_STATUS:-0}" TOOL_INSTALL_STATUS="${TOOL_INSTALL_STATUS:-0}" \
        HOOK_STATUS="${HOOK_STATUS:-0}" bash scripts/bootstrap.sh > "$tmp/bootstrap.log" 2>&1
)

# The task must stop before deployment if PATH disagrees with the selected mise tool.
status=0
TEST_MISMATCH_TOOL=bun run_bootstrap_task || status=$?
test "$status" -eq 1
grep -Fq 'bun did not resolve to the checkout-managed mise tool' "$tmp/bootstrap.log"
test ! -e "$tmp/.wslconfig"
test ! -e "$tmp/data/dotfiles-lsp"

# A personal Bun configuration is preserved and a frozen install failure stops the task.
lsp="$tmp/data/dotfiles-lsp"
mkdir -p "$lsp"
printf '[install]\nminimumReleaseAge = 86400\n' > "$tmp/custom-bunfig"
cp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
printf 'old manifest\n' > "$lsp/package.json"
status=0
run_bootstrap_task || status=$?
test "$status" -eq 1
grep -Fq 'bunfig.toml' "$tmp/bootstrap.log"
cmp "$tmp/custom-bunfig" "$lsp/bunfig.toml"
cmp "$lsp/package.json" <(printf 'old manifest\n')
test ! -e "$tmp/cache/dotfiles/zsh"
unlink "$lsp/bunfig.toml"

status=0
BUN_INSTALL_STATUS=41 run_bootstrap_task || status=$?
test "$status" -eq 41
grep -Fq 'Installing Bun language servers failed.' "$tmp/bootstrap.log"
test ! -e "$tmp/cache/dotfiles/zsh"
test ! -e "$tmp/uv-install-calls"

# An unmanaged launcher cannot install hooks or trigger a replacement uv environment.
ln -s "$tmp/bin/pre-commit" "$tmp/home/bin/pre-commit"
status=0
run_bootstrap_task || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/bootstrap.log"
test "$tmp/home/bin/pre-commit" -ef "$tmp/bin/pre-commit"
test ! -e "$tmp/uv-install-calls"
test ! -e "$tmp/home/hook-calls"
unlink "$tmp/home/bin/pre-commit"

status=0
PYTHON_INSTALL_STATUS=44 run_bootstrap_task || status=$?
test "$status" -eq 44
cmp "$tmp/uv-install-calls" <(printf 'python install\n')
test ! -e "$tmp/home/hook-calls"

: > "$tmp/uv-install-calls"
status=0
TOOL_INSTALL_STATUS=45 run_bootstrap_task || status=$?
test "$status" -eq 45
cmp "$tmp/uv-install-calls" <(printf '%s\n' 'python install' 'tool install')
test ! -e "$tmp/home/hook-calls"

# A failed hook install propagates, and retries reuse the uv-managed environment.
: > "$tmp/uv-install-calls"
status=0
HOOK_STATUS=47 run_bootstrap_task || status=$?
test "$status" -eq 47
grep -Fq 'Installing pre-commit hooks failed.' "$tmp/bootstrap.log"
run_bootstrap_task
cmp "$tmp/uv-install-calls" <(printf '%s\n' 'python install' 'tool install')
expected_hook='install --hook-type pre-commit --hook-type commit-msg --install-hooks'
cmp "$tmp/home/hook-calls" <(printf '%s\n' "$expected_hook" "$expected_hook")

# A missing launcher alone does not reinstall an existing uv environment.
unlink "$tmp/home/bin/pre-commit"
status=0
run_bootstrap_task || status=$?
test "$status" -eq 1
grep -Fq 'Expected uv-managed pre-commit' "$tmp/bootstrap.log"
cmp "$tmp/uv-install-calls" <(printf '%s\n' 'python install' 'tool install')
cmp "$tmp/home/hook-calls" <(printf '%s\n' "$expected_hook" "$expected_hook")

echo 'The bootstrap task preserves tool ownership and propagates failures.'
