#!/bin/bash
# Shared by bootstrap and pkgupd.

find_mise() {
    local binary resolved
    if [ -x "$HOME/.local/bin/mise" ] && [ -f "$HOME/.local/bin/mise" ]; then
        binary="$HOME/.local/bin/mise"
    else
        binary=$(type -P mise) || return
    fi
    case "$binary" in /*) ;; *) return 1 ;; esac
    resolved=$(/usr/bin/python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$binary") || return
    case "$resolved" in
        */Cellar/mise/*|*/Homebrew/*|*/.linuxbrew/*|*/homebrew/*) return 1 ;;
    esac
    printf '%s\n' "$binary"
}

check_mise_version() (
    local version
    cd / || return
    clear_mise_environment
    version=$("$1" --version) || return
    if ! /usr/bin/python3 -I -c '
import re, sys
m = re.match(r"^v?(\d+)\.(\d+)\.(\d+)(?:\s|$)", sys.argv[1])
sys.exit(m is None or tuple(map(int, m.groups())) < (2026, 12, 18))
' "$version"; then
        echo "Error: mise 2026.12.18 or later is required. Update $1 using its installation method." >&2
        return 1
    fi
)

clear_mise_environment() {
    local name
    for name in "${!MISE_@}"; do
        case "$name" in
            MISE_DATA_DIR|MISE_INSTALLS_DIR|MISE_CACHE_DIR|MISE_SHIMS_DIR|MISE_STATE_DIR) ;;
            *) unset "$name" ;;
        esac
    done
    unset "${!__MISE_@}"
}

# Keep mise operations independent of the caller's project and user/system configuration.
dotfiles_mise() (
    local repo_root=$1 binary
    shift
    binary=$(find_mise) || { echo "Error: Standalone mise was not found. Install mise and check your PATH." >&2; return 1; }
    clear_mise_environment
    cd / || return
    export MISE_CEILING_PATHS=/ MISE_CONFIG_DIR=/dev/null MISE_SYSTEM_CONFIG_DIR=/dev/null
    export MISE_GLOBAL_CONFIG_FILE="$repo_root/config/mise/config.toml"
    export MISE_SYSTEM_CONFIG_FILE="$repo_root/mise.toml"
    "$binary" "$@"
)

activate_dotfiles_mise_path() {
    local tool_paths tool_dir prefix=''
    tool_paths=$(dotfiles_mise "$1" bin-paths) || return
    while IFS= read -r tool_dir; do
        [ -n "$tool_dir" ] || continue
        prefix="$prefix$tool_dir:"
    done <<< "$tool_paths"
    export PATH="$prefix$HOME/.local/bin:$PATH"
}

require_dotfiles_tool() {
    local repo_root=$1 tool=$2 expected actual
    if expected=$(dotfiles_mise "$repo_root" which "$tool") &&
        actual=$(type -P "$tool") &&
        [ "$(type -t "$tool")" = file ] &&
        [ -x "$expected" ] && [ "$actual" -ef "$expected" ]; then
        return 0
    fi
    printf 'Error: %s did not resolve to the checkout-managed mise tool. Run mise bootstrap in the checkout and check your PATH.\n' "$tool" >&2
    return 1
}

dotfiles_cask_candidates() {
    local repo_root=$1 status
    status=$(dotfiles_mise "$repo_root" bootstrap packages status --json) || return
    /usr/bin/python3 -I -c '
import json, re, sys
casks = json.load(sys.stdin)["brew-cask"]
if casks.get("available") is not True:
    sys.exit("Error: The mise Cask manager is unavailable.")
names = set()
for item in casks["packages"]:
    name, state = item["package"], item["state"]
    if not re.fullmatch(r"[a-z0-9][a-z0-9_.+-]*", name) or name in names:
        sys.exit("Error: Unexpected Cask name.")
    names.add(name)
    if state not in {"installed", "missing", "skipped"}:
        sys.exit("{}: {}".format(name, item.get("reason", state)))
    if state != "installed" or item.get("managed_by") != "mise":
        continue
    version = item["installed_version"]
    if not re.fullmatch(r"\S+", version):
        sys.exit("Error: Unexpected installed Cask version.")
    print(name, version)
' <<< "$status"
}

dotfiles_caskroom_conflict() {
    local token=$1 path
    # mise uses /opt/homebrew for Casks on both architectures. Intel
    # Homebrew (including under Rosetta) can also have a separate record.
    for path in "/opt/homebrew/Caskroom/$token/.metadata" "/usr/local/Caskroom/$token"; do
        if [ -e "$path" ] || [ -L "$path" ]; then
            printf 'Skipping %s because a conflicting Caskroom entry exists at %s.\n' "$token" "$path" >&2
            return 0
        fi
    done
    return 1
}

# Check before generating a candidate and again when installing it.
check_bun_destination() {
    local repo_root=$1 lsp_dir=$2
    local file
    if [ -L "$lsp_dir" ] || [ -L "$lsp_dir/node_modules" ]; then
        echo "Error: Refusing to install LSPs through a symlink in $lsp_dir." >&2
        return 1
    fi
    for file in "$lsp_dir" "$lsp_dir/node_modules"; do
        if [ -e "$file" ] && [ ! -d "$file" ]; then
            echo "Error: Expected a directory at $file." >&2
            return 1
        fi
    done
    for file in package.json bun.lock bunfig.toml; do
        if [ -L "$lsp_dir/$file" ] || { [ -e "$lsp_dir/$file" ] && [ ! -f "$lsp_dir/$file" ]; }; then
            echo "Error: Expected a regular file at $lsp_dir/$file." >&2
            return 1
        fi
    done
    if [ -f "$lsp_dir/bunfig.toml" ] &&
        ! cmp -s "$repo_root/packages/bun-lsp/bunfig.toml" "$lsp_dir/bunfig.toml"; then
        echo "Error: Keeping the existing $lsp_dir/bunfig.toml. Move it aside and rerun the command." >&2
        return 1
    fi
}

install_bun_language_servers() {
    local repo_root=$1
    local lsp_dir="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles-lsp"
    check_bun_destination "$repo_root" "$lsp_dir" || return
    mkdir -p "$lsp_dir" || return
    cp "$repo_root/packages/bun-lsp/"{package.json,bun.lock,bunfig.toml} "$lsp_dir/" || return
    (cd "$lsp_dir" && bun install --frozen-lockfile --ignore-scripts)
}
