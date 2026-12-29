#!/bin/bash
set -euo pipefail

# shellcheck source=tests/clear-git-env.sh
source "$(dirname "$0")/clear-git-env.sh"

case "$#:${1-}" in
    0:|1:--before-setup)
        echo "Checking configuration deployment, setup prerequisites, and dependency lifecycle..."
        bash scripts/generate-mise.sh dotfiles | cmp - dotfiles.toml
        bash scripts/generate-mise.sh apt | cmp - packages/apt.toml
        ./tests/test-pkgupd.sh
        ./tests/test-plugin-restore.sh
        ./tests/test-dotfile-links.sh
        bash tests/test-mise-dotfiles.sh
        ./tests/test-wsl-config.sh
        ./tests/test-config-deployment.sh
        PYTHONDONTWRITEBYTECODE=1 python3 tests/test_config_parent_links.py
        ./tests/test-setup-policy.sh
        ./tests/test-dependency-eol.sh
        if [ "$#" -eq 1 ]; then exit 0; fi
        ;;
    1:--after-setup) ;;
    *) echo "Usage: $0 [--before-setup|--after-setup]" >&2; exit 2 ;;
esac

echo "Checking isolated dotfile deployment with mise..."
bash tests/test-mise-dotfiles.sh --real-mise "$(command -v mise)"

if [ "$(uname -s)" = Linux ]; then
    echo "Checking Ubuntu prerequisites with mise..."
    (
        # shellcheck source=scripts/lib/dotfiles.sh
        source scripts/lib/dotfiles.sh
        dotfiles_mise_config "$PWD" "$PWD/packages/apt.toml" '' bootstrap packages status --json
    ) | python3 -c '
import json
from pathlib import Path
import sys

expected = {line.partition("#")[0].strip() for line in Path(sys.argv[1]).read_text().splitlines()} - {""}
manager = json.load(sys.stdin)["apt"]
states = {entry["package"]: entry["state"] for entry in manager["packages"]}
assert manager["available"] and states == dict.fromkeys(expected, "installed"), states
' packages/apt.txt
fi

TMP_ROOT=$(mktemp -d /tmp/dotfiles-smoke.XXXXXX)
HERDR_SESSION_NAME="dotfiles-smoke-$$"
HERDR_SERVER_PID=""
HERDR_TEST_CONFIG="$TMP_ROOT/config/herdr/config.toml"

cleanup() {
    HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
        XDG_CONFIG_HOME="$TMP_ROOT/config" \
        herdr session stop "$HERDR_SESSION_NAME" >/dev/null 2>&1 || true
    if [ -n "$HERDR_SERVER_PID" ]; then
        kill "$HERDR_SERVER_PID" >/dev/null 2>&1 || true
        wait "$HERDR_SERVER_PID" >/dev/null 2>&1 || true
    fi
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

# Select this worktree for every configured Neovim, including RPC children.
repo_root=$PWD
data_home=${XDG_DATA_HOME:-$HOME/.local/share}
mkdir -p "$TMP_ROOT/config" "$TMP_ROOT/data/nvim"
ln -s "$repo_root/config/nvim" "$TMP_ROOT/config/nvim"
cp -R "$data_home/${NVIM_APPNAME:-nvim}/lazy" "$TMP_ROOT/data/nvim/lazy"
# Mason-generated launchers may contain absolute installation paths.
ln -s "$data_home/${NVIM_APPNAME:-nvim}/mason" "$TMP_ROOT/data/nvim/mason"
ln -s "$data_home/dotfiles-lsp" "$TMP_ROOT/data/dotfiles-lsp"
cp config/nvim/lazy-lock.json "$TMP_ROOT/lazy-lock.json"
review_nvim() {
    NVIM_APPNAME=nvim XDG_CONFIG_HOME="$TMP_ROOT/config" XDG_DATA_HOME="$TMP_ROOT/data" \
        XDG_STATE_HOME="$TMP_ROOT/nvim-state" XDG_CACHE_HOME="$TMP_ROOT/nvim-cache" \
        DOTFILES_LAZY_WORK_LOCK="$TMP_ROOT/lazy-lock.json" \
        DOTFILES_EXPECTED_LOCK="$repo_root/config/nvim/lazy-lock.json" \
        DOTFILES_TEST_INIT="$repo_root/config/nvim/init.lua" "$@"
}
mkdir -p "$TMP_ROOT/unrelated/nvim"
printf 'error("unexpected user configuration")\n' > "$TMP_ROOT/unrelated/nvim/init.lua"
XDG_CONFIG_HOME="$TMP_ROOT/unrelated" review_nvim ./scripts/run-nvim-check.sh '
    local expected = assert(vim.uv.fs_realpath(vim.env.DOTFILES_TEST_INIT))
    assert(vim.uv.fs_realpath(vim.env.MYVIMRC) == expected, "Neovim loaded a different checkout")
'

python3 tests/test_mixed_plugin_restore.py

echo "Checking Neovim failure propagation..."
./tests/test-nvim-check.sh

echo "Checking locked Neovim plugin revisions..."
review_nvim ./scripts/run-nvim-check.sh 'dofile("scripts/verify-nvim-lock.lua")'

echo "Checking Neovim plugin initialization..."
review_nvim ./scripts/run-nvim-check.sh 'dofile("tests/test-nvim-plugin-init.lua")'

echo "Checking Telescope search, previews, and keymaps..."
review_nvim nvim --headless -u NONE -i NONE -l tests/test-telescope.lua

echo "Checking native completion, LSP progress, and Gitsigns blame..."
review_nvim nvim --headless -u NONE -i NONE -l tests/test-native-editor.lua

echo "Checking CLI startup..."
git --version >/dev/null
lazygit --version >/dev/null
gh --version >/dev/null
for tool in lazygit rg gh herdr zoxide fzf nvim bun uv go; do
    test "$(command -v "$tool")" -ef "$(mise which "$tool")"
done
mise_config_home=${XDG_CONFIG_HOME:-$HOME/.config}
case "$mise_config_home" in /*) ;; *) mise_config_home="$HOME/.config" ;; esac
dev_link="$mise_config_home/mise/conf.d/dev.toml"
if [ -L "$dev_link" ] && [ "$dev_link" -ef "$repo_root/config/mise/dev.toml" ]; then
    test "$(command -v osv-scanner)" -ef "$(mise which osv-scanner)"
    osv-scanner --version >/dev/null
fi

echo "Checking that project mise versions take precedence..."
mkdir -p "$TMP_ROOT/mise-project"
printf '[tools]\ngo = "1.24.0"\n' > "$TMP_ROOT/mise-project/mise.toml"
mise -C "$TMP_ROOT/mise-project" ls go --project --json | python3 -c '
import json, sys
from pathlib import Path

config = Path(sys.argv[1]).resolve()
assert any(item["requested_version"] == "1.24.0" and Path(item["source"]["path"]).resolve() == config
           for item in json.load(sys.stdin))
' "$TMP_ROOT/mise-project/mise.toml"

echo "Checking the Zsh prompt..."
ZDOTDIR="$TMP_ROOT" zsh -df tests/test-zsh-prompt.zsh "$TMP_ROOT"

echo "Checking cached Zsh completions..."
ZSH_COMPLETION_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/zsh"
test -s "$ZSH_COMPLETION_DIR/uv.zsh"
test -s "$ZSH_COMPLETION_DIR/herdr.zsh"
zsh -dfc 'autoload -Uz compinit && compinit -i -d "$1"; source "$2"; source "$3"' \
    _ "$TMP_ROOT/zcompdump" "$ZSH_COMPLETION_DIR/uv.zsh" "$ZSH_COMPLETION_DIR/herdr.zsh"

echo "Checking Zsh completion permission checks..."
./tests/test-zsh-completion.sh

echo "Checking Zsh environment initialization with an existing Cargo environment..."
mkdir -p "$TMP_ROOT/zsh-home/.cargo"
printf 'export DOTFILES_TEST_CARGO_LOADED=1\n' > "$TMP_ROOT/zsh-home/.cargo/env"
ln -s "$PWD/config/zsh/.zshenv" "$TMP_ROOT/zsh-home/.zshenv"
ln -s "$PWD/config/zsh/.zshrc" "$TMP_ROOT/zsh-home/.zshrc"
HOME="$TMP_ROOT/zsh-home" ZDOTDIR="$TMP_ROOT/zsh-home" zsh -dfc '
    unset DOTFILES_TEST_CARGO_LOADED skip_global_compinit
    source "$ZDOTDIR/.zshenv" || exit 1
    [[ "$skip_global_compinit" = 1 && -z "${DOTFILES_TEST_CARGO_LOADED:-}" ]]
'
unlink "$TMP_ROOT/zsh-home/.zshrc"
printf '# personal zshrc\n' > "$TMP_ROOT/zsh-home/.zshrc"
ZDOTDIR="$TMP_ROOT/zsh-home" zsh -dfc 'unset skip_global_compinit; source "$ZDOTDIR/.zshenv"; [[ -z ${skip_global_compinit-} ]]'

echo "Checking ripgrep search..."
printf 'alpha\nbeta\n' > "$TMP_ROOT/search.txt"
test "$(rg --no-filename '^beta$' "$TMP_ROOT/search.txt")" = "beta"

echo "Checking fzf filtering..."
test "$(printf 'apple\nbanana\n' | fzf --filter=banana)" = "banana"
ZDOTDIR="$TMP_ROOT" zsh -dfic '
    source "$1"
    [[ $(bindkey -M viins "^R") == *" fzf-history-widget" &&
       $(bindkey -M viins "^T") == *" fzf-file-widget" &&
       $(bindkey -M viins "\ec") == *" fzf-cd-widget" ]]
' _ "$PWD/config/zsh/.zshrc"

echo "Checking Rio installation scope and key bindings..."
mise bootstrap packages status --json | python3 -c '
import json, sys

manager = json.load(sys.stdin).get("brew-cask", {})
casks = {entry["package"]: entry["state"] for entry in manager.get("packages", [])}
expected = {"rio", "font-udev-gothic-nf"}
if sys.platform == "darwin":
    assert all(casks.get(name) == "installed" for name in expected), casks
else:
    assert all(casks.get(name, "skipped") == "skipped" for name in expected), casks
'
bun -e '
    import assert from "node:assert/strict";
    import config from "./config/rio/config.toml";
    import lazygit from "./config/lazygit/config.yml";
    import mise from "./config/mise/config.toml";
    import miseDev from "./config/mise/dev.toml";
    assert.ok(!Object.hasOwn(mise.tools, "copilot"));
    assert.ok(!Object.hasOwn(mise.tool_alias, "copilot"));
    assert.ok(!Object.hasOwn(mise.tools, "osv-scanner"));
    assert.ok(Object.hasOwn(miseDev.tools, "osv-scanner"));
    assert.ok(Object.hasOwn(miseDev.tool_alias, "osv-scanner"));
    assert.ok(!Object.hasOwn(miseDev.tools, "copilot"));
    assert.ok(!Object.hasOwn(miseDev.tool_alias, "copilot"));
    for (const profile of [mise, miseDev]) {
        assert.ok(!Object.hasOwn(profile.env ?? {}, "COPILOT_AUTO_UPDATE"));
    }
    for (const cask of ["rio", "font-udev-gothic-nf"]) {
        assert.equal(mise.bootstrap.packages["brew-cask:" + cask].os, "macos");
    }
    assert.equal(config.colors.background, "#1a1b26");
    assert.equal(config.colors.foreground, "#c0caf5");
    assert.equal(lazygit.gui.theme.defaultFgColor[0], config.colors.foreground);
    assert.equal(lazygit.gui.theme.selectedLineBgColor[0], config.colors["selection-background"]);
    assert.equal(config.fonts.family, "UDEV Gothic NFLG");
    assert.deepEqual(config.fonts.features, ["liga", "calt"]);
    assert.equal(config.window.columns, 160);
    assert.equal(config.window.rows, 48);
    assert.equal(config.window.opacity, 0.7);
    assert.equal(config.platform.windows.window.opacity, 1.0);
    assert.equal(config.window.blur, false);
    assert.equal(config.platform.macos.window.decorations, "Enabled");
    const keys = config.bindings.keys;
    for (const key of ["c", "v"]) {
        assert.ok(!keys.some(b => b.key.toLowerCase() === key && b.with?.trim().toLowerCase() === "control"));
    }
    assert.equal(keys.find(b => b.key === "t" && b.with === "super")?.esc, "\x02c");
'

echo "Checking Herdr configuration and session lifecycle..."
mkdir -p "$TMP_ROOT/config/herdr" "$TMP_ROOT/project"
cp "$PWD/config/herdr/config.toml" "$HERDR_TEST_CONFIG"

editor_popup=$(bun -e '
    import assert from "node:assert/strict";
    import config from "./config/herdr/config.toml";
    assert.equal(config.keys.prefix, "ctrl+b");
    for (const [key, tool] of [["prefix+ctrl+g", "lazygit"], ["prefix+ctrl+e", "nvim"]]) {
        const bindings = config.keys.command.filter(binding => binding.key === key);
        assert.equal(bindings.length, 1, key);
        assert.equal(bindings[0].type, "popup", key);
        assert.equal(bindings[0].command.split(" ")[0], tool, key);
        if (tool === "nvim") console.log(bindings[0].command);
    }
')
(
    cd "$TMP_ROOT/project"
    review_nvim sh -c "$editor_popup \"\$@\"" _ --headless -i NONE \
        -c 'if &filetype !=# "oil" || bufname() !=# "oil://" . getcwd() . "/" | cquit 1 | endif' -c qa
)
HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
    XDG_CONFIG_HOME="$TMP_ROOT/config" \
    herdr --session "$HERDR_SESSION_NAME" server >/dev/null 2>&1 &
HERDR_SERVER_PID=$!
for _ in {1..50}; do
    if HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
        XDG_CONFIG_HOME="$TMP_ROOT/config" \
        herdr --session "$HERDR_SESSION_NAME" workspace list >/dev/null 2>&1; then
        break
    fi
    sleep 0.1
done
HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
    XDG_CONFIG_HOME="$TMP_ROOT/config" \
    herdr --session "$HERDR_SESSION_NAME" workspace list >/dev/null
HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
    XDG_CONFIG_HOME="$TMP_ROOT/config" \
    herdr --session "$HERDR_SESSION_NAME" workspace create \
        --cwd "$TMP_ROOT/project" \
        --label project \
        --focus >/dev/null
HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
    XDG_CONFIG_HOME="$TMP_ROOT/config" \
    herdr --session "$HERDR_SESSION_NAME" workspace list | grep -q project
HERDR_CONFIG_PATH="$HERDR_TEST_CONFIG" \
    XDG_CONFIG_HOME="$TMP_ROOT/config" \
    herdr session stop "$HERDR_SESSION_NAME" >/dev/null
wait "$HERDR_SERVER_PID"
HERDR_SERVER_PID=""

echo "Checking Rio startup and fallback after Herdr startup failure..."
./tests/test-rio-herdr-fallback.sh

echo "Checking zoxide database operations..."
mkdir -p "$TMP_ROOT/zoxide-data"
_ZO_DATA_DIR="$TMP_ROOT/zoxide-data" zoxide add "$TMP_ROOT/project"
test "$(_ZO_DATA_DIR="$TMP_ROOT/zoxide-data" zoxide query project)" = "$TMP_ROOT/project"

echo "Checking Bun execution..."
test "$(bun -e 'console.log(1 + 1)')" = "2"

echo "Checking Go compilation and execution..."
printf 'package main\nimport "fmt"\nfunc main() { fmt.Print("ok") }\n' > "$TMP_ROOT/main.go"
test "$(go run "$TMP_ROOT/main.go")" = "ok"

echo "Checking the persistent pre-commit tool and Python execution through uv..."
"$(uv tool dir)/pre-commit/bin/pre-commit" --version
test "$(uv run --no-project --python "$(command -v python3)" python -c 'print(1 + 1)')" = "2"

echo "Checking that JS and TS buffers keep ts_ls disabled..."
mkdir -p "$TMP_ROOT/typescript"
printf '{"private":true}\n' > "$TMP_ROOT/typescript/package.json"
for ext in js jsx ts tsx; do
    touch "$TMP_ROOT/typescript/smoke.$ext"
    review_nvim ./scripts/run-nvim-check.sh '
        assert(not vim.lsp.is_enabled("ts_ls"), "ts_ls was enabled")
        assert(#vim.lsp.get_clients({ name = "ts_ls" }) == 0, "ts_ls started")
    ' "$TMP_ROOT/typescript/smoke.$ext"
done

echo "Checking LuaLS, Marksman, and gopls in real project buffers..."
native_project="$TMP_ROOT/native-project"
mkdir -p "$native_project"
git -C "$native_project" init -q
printf '{}\n' > "$native_project/.luarc.json"
printf 'function hello() return "hello" end\n' > "$native_project/smoke.lua"
printf '# Smoke heading\n' > "$native_project/smoke.md"
printf 'module example.test/smoke\n\ngo 1.22\n' > "$native_project/go.mod"
printf 'package smoke\nfunc Hello() string { return "hello" }\n' > "$native_project/smoke.go"
for spec in lua_ls:lua marksman:md gopls:go; do
    DOTFILES_TEST_PROJECT="$native_project" DOTFILES_TEST_LSP="${spec%%:*}" \
        review_nvim ./scripts/run-nvim-check.sh 'dofile("tests/test-native-lsp.lua")' "$native_project/smoke.${spec##*:}"
done

echo "Checking Python, HTML, CSS, and JSON language servers through Bun..."
mkdir -p "$TMP_ROOT/bun-lsp"
git -C "$TMP_ROOT/bun-lsp" init -q
# An invalid project-local runtime config must not prevent any managed LSP from starting.
printf '[invalid TOML\n' > "$TMP_ROOT/bun-lsp/bunfig.toml"
printf '{"typeCheckingMode":"basic"}\n' > "$TMP_ROOT/bun-lsp/pyrightconfig.json"
printf 'answer: int = "wrong"\n' > "$TMP_ROOT/bun-lsp/smoke.py"
printf '<!doctype html><html><body>smoke</body></html>\n' > "$TMP_ROOT/bun-lsp/smoke.html"
printf 'body { color: red; }\n' > "$TMP_ROOT/bun-lsp/smoke.css"
printf '{"answer":42}\n' > "$TMP_ROOT/bun-lsp/smoke.json"
for spec in pyright:py html:html cssls:css jsonls:json; do
    (
        repo_root=$PWD
        cd "$TMP_ROOT/bun-lsp"
        DOTFILES_TEST_LSP="${spec%%:*}" DOTFILES_TEST_ROOT="$repo_root" review_nvim "$repo_root/scripts/run-nvim-check.sh" \
            'dofile(vim.env.DOTFILES_TEST_ROOT .. "/tests/test-bun-lsp.lua")' "smoke.${spec##*:}"
    )
done

echo "Checking Neovim Markdown rendering with bundled parsers..."
mkdir -p "$TMP_ROOT/markdown"
cp tests/fixtures/markdown.md "$TMP_ROOT/markdown/smoke.md"
review_nvim ./scripts/run-nvim-check.sh 'dofile("tests/test-markdown-render.lua")' "$TMP_ROOT/markdown/smoke.md"

echo "Checking the Oil floating explorer and file navigation..."
mkdir -p "$TMP_ROOT/oil/child"
printf 'Oil float test\n' > "$TMP_ROOT/oil/child/file with spaces.txt"
DOTFILES_OIL_TEST_DIR="$TMP_ROOT/oil" review_nvim ./scripts/run-nvim-check.sh \
    'dofile("tests/test-oil-float.lua")'

echo "All smoke tests passed."
