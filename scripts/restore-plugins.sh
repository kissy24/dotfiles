#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
nvim_dir="$config_home/${NVIM_APPNAME:-nvim}"
if [ "$nvim_dir" -ef "$repo_root/.config/nvim" ]; then
    echo "Restoring locked Neovim plugins..."
    (
        stage=$(mktemp -d)
        trap 'rm -rf "$stage"' EXIT
        export DOTFILES_LAZY_WORK_LOCK="$stage/lazy-lock.json"
        export DOTFILES_EXPECTED_LOCK="$stage/expected.json"
        export DOTFILES_VERIFY_LOCK="$repo_root/scripts/verify-nvim-lock.lua"
        cp "$nvim_dir/lazy-lock.json" "$DOTFILES_EXPECTED_LOCK"
        cp "$DOTFILES_EXPECTED_LOCK" "$DOTFILES_LAZY_WORK_LOCK"
        # Startup installs missing plugins and may record stale HEADs of existing ones.
        "$repo_root/scripts/run-nvim-check.sh" 'assert(require("lazy.core.config").options.lockfile == vim.env.DOTFILES_LAZY_WORK_LOCK)' -u "$nvim_dir/init.lua"
        cp "$DOTFILES_EXPECTED_LOCK" "$DOTFILES_LAZY_WORK_LOCK"
        "$repo_root/scripts/run-nvim-check.sh" 'vim.cmd("Lazy! restore"); dofile(vim.env.DOTFILES_VERIFY_LOCK)' -u "$nvim_dir/init.lua"
    )
else
    echo "- Skipping Neovim plugin restore: $nvim_dir is not the checkout configuration"
fi

sheldon_dir=${SHELDON_CONFIG_DIR:-$config_home/sheldon}
sheldon_config=${SHELDON_CONFIG_FILE:-$sheldon_dir/plugins.toml}
if [ "$sheldon_config" -ef "$repo_root/.config/sheldon/plugins.toml" ]; then
    echo "Locking Sheldon plugins..."
    sheldon --config-file "$sheldon_config" lock
else
    echo "- Skipping Sheldon lock: $sheldon_config is not the checkout configuration"
fi
