#!/bin/bash
set -euo pipefail
repo_root=$(cd "$(dirname "$0")/.." && pwd)
tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT
mkdir -p "$tmp_root/bin" "$tmp_root/config/nvim"
export PATH="$tmp_root/bin:$PATH" XDG_CONFIG_HOME="$tmp_root/config" CALLS="$tmp_root/calls"
unset NVIM_APPNAME
cat > "$tmp_root/bin/nvim" <<'NVIM'
#!/bin/bash
set -eu
cmp "$DOTFILES_EXPECTED_LOCK" "$DOTFILES_LAZY_WORK_LOCK"
case "$DOTFILES_NVIM_CHECK" in
    *"Lazy! restore"*) test -f "$DOTFILES_VERIFY_LOCK" ;;
    *) echo stale > "$DOTFILES_LAZY_WORK_LOCK"; exit 0 ;;
esac
test "$2" = -u
test "$3" = "$XDG_CONFIG_HOME/nvim/init.lua"
echo nvim >> "$CALLS"
NVIM
chmod +x "$tmp_root/bin/nvim"
touch "$XDG_CONFIG_HOME/nvim/init.lua"
"$repo_root/scripts/restore-plugins.sh"
test ! -e "$CALLS"

# A legacy parent link and separate managed links resolve to the same configuration.
mv "$XDG_CONFIG_HOME" "$tmp_root/personal"
ln -s "$repo_root/.config" "$XDG_CONFIG_HOME"
"$repo_root/scripts/restore-plugins.sh"
test "$(cat "$CALLS")" = nvim
unlink "$XDG_CONFIG_HOME"
mkdir "$XDG_CONFIG_HOME"
ln -s "$repo_root/.config/nvim" "$XDG_CONFIG_HOME/nvim"
rm "$CALLS"
NVIM_APPNAME=personal "$repo_root/scripts/restore-plugins.sh"
test ! -e "$CALLS"
"$repo_root/scripts/restore-plugins.sh"
test "$(cat "$CALLS")" = nvim
