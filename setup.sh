#!/bin/bash
set -Eeuo pipefail

SCRIPT_DIR=$(dirname "$0")
REPO_ROOT=$(cd -P -- "$SCRIPT_DIR" && pwd -P)
FORCE=0
DEV=0

# shellcheck source=scripts/lib/dotfiles.sh
source "$REPO_ROOT/scripts/lib/dotfiles.sh"

usage() {
    cat <<'EOF'
Usage: ./setup.sh [--dev] [--force]

  --dev      Enable tools for developing these dotfiles
  --force    Back up and replace existing dotfiles instead of skipping them
  --help     Show this help
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dev)
            DEV=1
            shift
            ;;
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

install_apt_prerequisites() {
    if ! command -v apt-get >/dev/null 2>&1; then
        echo "Error: Linux support requires an Ubuntu/Debian environment with apt-get." >&2
        exit 1
    fi
    local package
    local -a apt_packages=()
    while IFS= read -r package || [ -n "$package" ]; do
        [[ $package =~ ^[[:space:]]*$ || $package =~ ^[[:space:]]*'#' ]] && continue
        if [ "$(dpkg-query -W -f='${Status}' -- "$package" 2>/dev/null)" != 'install ok installed' ]; then
            apt_packages+=("$package")
        fi
    done < "$REPO_ROOT/packages/apt.txt"
    [ "${#apt_packages[@]}" -gt 0 ] || return 0
    if [ "$EUID" -eq 0 ]; then
        apt-get update
        apt-get install -y --no-upgrade --no-remove -- "${apt_packages[@]}"
    else
        sudo apt-get update
        sudo apt-get install -y --no-upgrade --no-remove -- "${apt_packages[@]}"
    fi
}

case "$(uname -s):$(uname -m)" in
    Darwin:arm64|Darwin:x86_64|Linux:aarch64|Linux:arm64|Linux:x86_64) ;;
    *) echo "Error: Unsupported OS or architecture ($(uname -sm))." >&2; exit 1 ;;
esac

# Setup does not need GitHub API credentials. Keep them out of package and hook installs.
unset GITHUB_TOKEN GH_TOKEN
# Neither mise nor the other installers should start in the caller's project.
cd /

if ! /bin/bash "$REPO_ROOT/scripts/generate-mise.sh" dotfiles | cmp -s - "$REPO_ROOT/dotfiles.toml"; then
    cat >&2 <<'EOF'
Error: dotfiles.toml is missing or out of date. Regenerate it from the checkout root.
  bash scripts/generate-mise.sh dotfiles > dotfiles.toml
EOF
    exit 1
fi

step="Checking system prerequisites"
trap 'printf "Error: %s failed. Resolve the error above and rerun ./setup.sh.\n" "$step" >&2' ERR
if [ "$(uname -s)" = Linux ]; then
    step="Installing Ubuntu prerequisites"
    echo "$step..."
    install_apt_prerequisites
elif ! xcode-select -p >/dev/null 2>&1; then
    echo "Error: Install Apple's Command Line Tools with xcode-select --install, then rerun ./setup.sh." >&2
    exit 1
fi
git_version=$(/usr/bin/git --version)
/usr/bin/python3 -I -c '
import re, sys
version = re.search(r"\bgit version (\d+)\.(\d+)", sys.argv[1])
if version is None or tuple(map(int, version.groups())) < (2, 19):
    sys.exit("Error: System Git 2.19 or later is required for Neovim plugin cloning.")
' "$git_version"

step="Installing mise"
echo "$step..."
install_mise

step="Deploying mise configuration"
deploy_dotfiles "$REPO_ROOT" "$HOME" "$FORCE" mise
mise_config="$(mise_config_home "$HOME")/mise/config.toml"
mise_config_linked=0
if [ -L "$mise_config" ] && [ "$(readlink "$mise_config")" = "$REPO_ROOT/config/mise/config.toml" ]; then
    mise_config_linked=1
else
    echo "Warning: mise configuration not linked at $mise_config. Setup will use the checkout configuration." >&2
fi
if [ "$DEV" -eq 1 ]; then
    step="Deploying mise development configuration"
    deploy_dotfiles "$REPO_ROOT" "$HOME" "$FORCE" mise-dev
fi
mise_dev_config=$(managed_mise_dev_config "$REPO_ROOT" "$HOME")
if [ "$DEV" -eq 1 ] && [ -z "$mise_dev_config" ]; then
    echo "Error: Could not enable the mise development profile at $(mise_config_home "$HOME")/mise/conf.d/dev.toml. Resolve the conflict above and rerun ./setup.sh --dev." >&2
    exit 1
fi

step="Installing mise tools"
echo "$step..."
dotfiles_mise_with_dev_config "$REPO_ROOT" "$mise_dev_config" bootstrap --only tools
activate_dotfiles_mise_path "$REPO_ROOT"
for tool in bun uv nvim; do
    require_dotfiles_tool "$REPO_ROOT" "$tool"
done

step="Installing macOS apps and fonts"
install_dotfiles_casks "$REPO_ROOT"

step="Deploying configuration links"
deploy_dotfiles "$REPO_ROOT" "$HOME" "$FORCE" other

step="Running the mise bootstrap task"
DOTFILES_BOOTSTRAP_SCRIPT="$REPO_ROOT/scripts/bootstrap.sh" DOTFILES_BOOTSTRAP_FORCE="$FORCE" \
    dotfiles_mise_config "$REPO_ROOT" "$REPO_ROOT/scripts/bootstrap.toml" '' bootstrap --only task

step="Checking installed CLI tools"
for tool in lazygit rg gh herdr zoxide fzf nvim bun uv; do
    executable=$(dotfiles_mise "$REPO_ROOT" which "$tool")
    "$executable" --version
done
executable=$(dotfiles_mise "$REPO_ROOT" which go)
"$executable" version
if [ -n "$mise_dev_config" ]; then
    executable=$(dotfiles_mise_with_dev_config "$REPO_ROOT" "$mise_dev_config" which osv-scanner)
    "$executable" --version
fi

if [ "$mise_config_linked" -eq 1 ]; then
    echo "Setup complete. Restart your terminal."
else
    echo "Setup finished with the existing mise configuration preserved. To complete migration, merge the checkout's mise settings into your global configuration, restart your terminal, and verify the active tools with mise which (for example, mise which nvim)." >&2
fi
