#!/bin/bash
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" LOG="$tmp/calls"
cat > "$tmp/brew" <<'BREW'
#!/bin/bash
set -eu
echo "$*" >> "$LOG"
case "$*" in
    update) ;;
    'outdated --verbose') echo "${CANDIDATES-neovim}"; exit "${STATUS:-0}" ;;
    upgrade)
        test "$HOMEBREW_NO_INSTALL_CLEANUP" = 1
        test "$HOMEBREW_NO_AUTOREMOVE" = 1
        test "$HOMEBREW_NO_AUTO_UPDATE" = 1 ;;
    *) exit 2 ;;
esac
BREW
chmod +x "$tmp/brew"
pkgupd="$PWD/.local/bin/pkgupd"
"$pkgupd" <<< y > "$tmp/output"
grep -qx neovim "$tmp/output"
printf 'update\noutdated --verbose\nupgrade\n' | cmp - "$LOG"
: > "$LOG"
"$pkgupd" <<< ''
"$pkgupd" --homebrew-only < /dev/null
CANDIDATES='' "$pkgupd" <<< y
status=0
STATUS=35 "$pkgupd" <<< y || status=$?
test "$status" -eq 35
test "$(grep -c '^upgrade$' "$LOG")" -eq 0
