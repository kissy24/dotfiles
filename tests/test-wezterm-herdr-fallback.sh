#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wezterm-herdr-test.XXXXXX")
ZSH_BIN=$(command -v zsh)
trap 'rm -rf "$TMP_ROOT"' EXIT

nvim --headless -u NONE -i NONE -l "$REPO_ROOT/tests/test-wezterm-default-prog.lua" \
    "$REPO_ROOT/.config/wezterm/wezterm.lua" "$TMP_ROOT"
mkdir "$TMP_ROOT/bin"
cat > "$TMP_ROOT/bin/zsh" <<'SH'
#!/bin/sh
test "$*" = -l || exit 1
echo fallback >> "$MARKER"
SH
cat > "$TMP_ROOT/bin/herdr" <<'SH'
#!/bin/sh
echo herdr >> "$MARKER"
exit "$HERDR_TEST_STATUS"
SH
chmod +x "$TMP_ROOT/bin/"{herdr,zsh}
export MARKER="$TMP_ROOT/calls"
for platform in windows darwin; do
    command=$(cat "$TMP_ROOT/$platform")
    : > "$MARKER"
    PATH="$TMP_ROOT/bin" HERDR_TEST_STATUS=0 "$ZSH_BIN" -dfc "$command"
    test "$(cat "$MARKER")" = herdr
    : > "$MARKER"
    PATH="$TMP_ROOT/bin" HERDR_TEST_STATUS=1 "$ZSH_BIN" -dfc "$command" 2>"$TMP_ROOT/stderr"
    test "$(cat "$MARKER")" = "$(printf 'herdr\nfallback')"
    grep -Fq 'hrrでセッションを再起動できます' "$TMP_ROOT/stderr"
done
echo "WezTerm default programs and Herdr fallback tests passed."
