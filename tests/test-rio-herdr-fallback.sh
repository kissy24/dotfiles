#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/rio-herdr-test.XXXXXX")
ZSH_BIN=$(command -v zsh)
trap 'rm -rf "$TMP_ROOT"' EXIT

cd "$REPO_ROOT"
OUTPUT="$TMP_ROOT" bun -e '
    import assert from "node:assert/strict";
    import { writeFileSync } from "node:fs";
    import config from "./.config/rio/config.toml";
    const windows = config.platform.windows.shell;
    assert.equal(config.shell.program, "zsh");
    assert.deepEqual(config.shell.args.slice(0, -1), ["-lic"]);
    assert.equal(windows.program, "wsl.exe");
    assert.deepEqual(windows.args.slice(0, -1),
        ["--distribution", "Ubuntu-24.04", "--cd", "~", "--exec", "zsh", "-lic"]);
    for (const [name, shell] of [["unix", config.shell], ["windows", windows]]) {
        let command = shell.args.at(-1);
        if (name === "windows") {
            // Windowsが外側の引用符を取り除いてからZshへ渡す。
            assert.match(command, /^"[^"]+"$/);
            command = command.slice(1, -1);
            assert.equal(command, config.shell.args.at(-1));
        }
        assert.match(command, /exec zsh -l$/);
        writeFileSync(process.env.OUTPUT + "/" + name, command);
    }
'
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
mkdir "$TMP_ROOT/no-herdr"
ln -s "$TMP_ROOT/bin/zsh" "$TMP_ROOT/no-herdr/zsh"
for platform in windows unix; do
    command=$(cat "$TMP_ROOT/$platform")
    : > "$MARKER"
    PATH="$TMP_ROOT/no-herdr" "$ZSH_BIN" -dfc "$command"
    test "$(cat "$MARKER")" = fallback
    : > "$MARKER"
    PATH="$TMP_ROOT/bin" HERDR_TEST_STATUS=0 "$ZSH_BIN" -dfc "$command"
    test "$(cat "$MARKER")" = herdr
    : > "$MARKER"
    PATH="$TMP_ROOT/bin" HERDR_TEST_STATUS=1 "$ZSH_BIN" -dfc "$command" 2>"$TMP_ROOT/stderr"
    test "$(cat "$MARKER")" = "$(printf 'herdr\nfallback')"
    grep -Fq 'hrrでセッションを再起動できます' "$TMP_ROOT/stderr"
done
echo "Rio shell settings and Herdr fallback tests passed."
