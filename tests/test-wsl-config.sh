#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/scripts" "$tmp/repo/config/wsl" "$tmp/windows"
cp "$root/scripts/"{install-wsl-config.sh,wsl_config.py} "$tmp/repo/scripts/"
cp "$root/config/wsl/.wslconfig" "$tmp/repo/config/wsl/"
install="$tmp/repo/scripts/install-wsl-config.sh"
export XDG_STATE_HOME="$tmp/state" DOTFILES_TEST_WSL=1 WSL_CONFIG_DEST="$tmp/windows/.wslconfig"
cp "$root/config/wsl/.wslconfig" "$WSL_CONFIG_DEST"
"$install" 1
"$install" remove
cmp "$root/config/wsl/.wslconfig" "$WSL_CONFIG_DEST"
printf 'personal\n' > "$WSL_CONFIG_DEST"
"$install" 0
grep -qx personal "$WSL_CONFIG_DEST"
"$install" 1
grep -qx personal "$tmp"/windows/.wslconfig.backup-*/original
"$install" 0
# The record binds the destination and survives checkout changes and reruns.
cp "$WSL_CONFIG_DEST" "$tmp/windows/other"
WSL_CONFIG_DEST="$tmp/windows/other" "$install" remove
cmp "$WSL_CONFIG_DEST" "$tmp/windows/other"
printf '# changed checkout\n' >> "$tmp/repo/config/wsl/.wslconfig"
"$install" remove
test ! -e "$WSL_CONFIG_DEST"
"$install" 0
printf '# user edit\n' >> "$WSL_CONFIG_DEST"
"$install" remove
grep -qx '# user edit' "$WSL_CONFIG_DEST"
"$install" 1
mv "$WSL_CONFIG_DEST" "$tmp/copy"
ln -s "$tmp/copy" "$WSL_CONFIG_DEST"
"$install" remove
test -L "$WSL_CONFIG_DEST"
