#!/bin/bash
set -Eeuo pipefail

REPO_ROOT=$(cd -P -- "$(dirname "$0")/.." && pwd -P)
case "$#:${1:-}" in
    1:0|1:1) FORCE=$1 ;;
    *) echo "Error: Run ./setup.sh to launch the bootstrap task." >&2; exit 2 ;;
esac

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

generate_zsh_caches() {
    local cache_home=${XDG_CACHE_HOME:-$HOME/.cache}
    local completion_dir="$cache_home/dotfiles/zsh"
    local zcompdump=${ZDOTDIR:-$HOME}/.zcompdump
    local temp_file

    echo "Generating Zsh completion caches..."
    mkdir -p "$completion_dir"

    temp_file=$(mktemp "$completion_dir/uv.zsh.XXXXXX")
    uv generate-shell-completion zsh > "$temp_file"
    mv "$temp_file" "$completion_dir/uv.zsh"

    temp_file=$(mktemp "$completion_dir/herdr.zsh.XXXXXX")
    herdr completion zsh > "$temp_file"
    mv "$temp_file" "$completion_dir/herdr.zsh"

    zsh -dfc 'autoload -Uz compinit && compinit -i -d "$1"' _ "$zcompdump"
}

install_pre_commit() (
    local tool_bin tool_dir pre_commit
    tool_bin=$(uv tool dir --bin)
    tool_dir=$(uv tool dir)
    pre_commit="$tool_bin/pre-commit"
    # A missing launcher alone does not mean the uv environment is new.
    if [ ! -e "$pre_commit" ] && [ ! -L "$pre_commit" ] &&
        [ ! -e "$tool_dir/pre-commit" ] && [ ! -L "$tool_dir/pre-commit" ]; then
        uv --no-config python install --no-bin 3.13
        uv --no-config tool install --no-build --no-python-downloads --managed-python \
            --exclude-newer '7 days' --python 3.13 pre-commit
    fi
    if [ ! -f "$pre_commit" ] || [ ! -x "$pre_commit" ] ||
        [ ! "$pre_commit" -ef "$tool_dir/pre-commit/bin/pre-commit" ]; then
        echo "Error: Expected uv-managed pre-commit at $pre_commit. Check uv tool list and move any unmanaged entry aside before rerunning ./setup.sh." >&2
        return 1
    fi
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
    cd "$REPO_ROOT"
    "$pre_commit" install --hook-type pre-commit --hook-type commit-msg --install-hooks
)

step="Resolving the dotfiles tool versions"
trap 'printf "Error: %s failed. Resolve the error above and rerun ./setup.sh.\n" "$step" >&2' ERR
# mise starts the bootstrap task in the home directory. Keep installers out of it.
cd /
for tool in bun uv nvim; do
    require_dotfiles_tool "$REPO_ROOT" "$tool"
done

step="Configuring WSL startup"
echo "$step..."
"$REPO_ROOT/scripts/install-wsl-config.sh" "$FORCE"

step="Installing Bun language servers"
echo "$step..."
install_bun_language_servers "$REPO_ROOT" "$FORCE"

step="Restoring plugins and installing missing Mason language servers"
"$REPO_ROOT/scripts/restore-plugins.sh" --install-lsp

step="Generating Zsh caches"
generate_zsh_caches

step="Installing pre-commit hooks"
echo "$step..."
install_pre_commit
