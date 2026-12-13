#!/bin/bash
set -Eeuo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd "$SCRIPT_DIR" && pwd)
FORCE=0

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

usage() {
    cat <<'EOF'
Usage: ./setup.sh [--force]

  --force    Back up and replace existing dotfiles instead of skipping them
  --help     Show this help
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --force)
            FORCE=1
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

load_brew_environment() {
    local brew_bin
    local shellenv
    local -a prefixes
    if ! brew_bin=$(command -v brew); then
        case "$(uname -sm)" in
            "Darwin arm64") prefixes=(/opt/homebrew /usr/local) ;;
            Darwin*) prefixes=(/usr/local /opt/homebrew) ;;
            Linux*) prefixes=(/home/linuxbrew/.linuxbrew) ;;
        esac
        local prefix
        for prefix in "${prefixes[@]}"; do
            if [ -x "$prefix/bin/brew" ]; then
                brew_bin="$prefix/bin/brew"
                break
            fi
        done
    fi
    if [ -z "$brew_bin" ]; then
        echo "Error: Homebrew is required. Install it from https://brew.sh/ and run brew shellenv as directed, then rerun ./setup.sh." >&2
        exit 1
    fi
    shellenv=$("$brew_bin" shellenv bash)
    eval "$shellenv"
}

install_apt_prerequisites() {
    if ! command -v apt-get >/dev/null 2>&1; then
        echo "Error: Linux support requires an Ubuntu/Debian environment with apt-get." >&2
        exit 1
    fi
    local package
    local -a apt_packages=()
    while IFS= read -r package || [ -n "$package" ]; do
        [[ $package =~ ^[[:space:]]*$ || $package =~ ^[[:space:]]*'#' ]] && continue
        apt_packages+=("$package")
    done < "$REPO_ROOT/packages/apt.txt"
    sudo apt-get update
    sudo apt-get install -y --no-upgrade --no-remove -- "${apt_packages[@]}"
}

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

case "$(uname -s)" in
    Darwin|Linux) ;;
    *) echo "Error: Unsupported OS." >&2; exit 1 ;;
esac

# Setup does not need GitHub API credentials. Keep them out of package and hook installs.
unset GITHUB_TOKEN GH_TOKEN

step="Loading Homebrew"
trap 'printf "Error: %s failed. Resolve the error above and rerun ./setup.sh.\n" "$step" >&2' ERR
load_brew_environment
if [ "$(uname -s)" = Linux ]; then
    step="Installing Ubuntu prerequisites"
    echo "$step..."
    install_apt_prerequisites
fi

step="Installing Homebrew packages"
echo "$step..."
# Keep bundle settings in the user's environment from enabling package removal.
HOMEBREW_BUNDLE_INSTALL_CLEANUP='' HOMEBREW_BUNDLE_FORCE_INSTALL_CLEANUP='' \
    HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_AUTOREMOVE=1 \
    brew bundle install --no-upgrade --file="$REPO_ROOT/Brewfile"

step="Deploying configuration links"
deploy_dotfiles "$REPO_ROOT" "$HOME" "$FORCE"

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

echo "Setup complete. Restart your terminal."
