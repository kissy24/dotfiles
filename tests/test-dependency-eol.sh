#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$tmp/bin" "$repo/scripts" "$repo/.github/workflows" \
    "$repo/.config/nvim/lua/"{base,plugins} "$repo/.config/sheldon"
cp "$root/scripts/check-dependency-eol.sh" "$repo/scripts/"
printf '  - repo: https://github.com/example/hook\n' > "$repo/.pre-commit-config.yaml"
printf 'github = "example/shell-plugin"\n' > "$repo/.config/sheldon/plugins.toml"
printf 'local lazyrepo = "https://github.com/example/lazy.nvim.git"\n' > "$repo/.config/nvim/lua/base/lazy.lua"
printf '    "example/nvim-plugin",\n' > "$repo/.config/nvim/lua/plugins/test.lua"
printf '  - uses: example/action@deadbeef\n' > "$repo/.github/workflows/test.yml"
for name in disabled deprecated missing invalid wrongtype offline healthy; do
    printf 'brew "%s"\n' "$name"
done > "$repo/Brewfile"
cat > "$tmp/bin/curl" <<'CURL'
#!/bin/bash
url=${!#}
case "$url" in
    */repos/*) healthy='{"archived":false,"disabled":false}' ;;
    */formula/*) healthy='{"disabled":false,"deprecated":false}' ;;
    *) exit 3 ;;
esac
if [ "$MODE" = failure ]; then
    case "$url" in
        */repos/Homebrew/install) echo '{"archived":true,"disabled":false}'; exit ;;
        */repos/Homebrew/brew) echo '{"archived":false,"disabled":true}'; exit ;;
        */repos/mason-org/mason-registry|*/formula/missing.json) echo '{}'; exit ;;
        */repos/LuaLS/lua-language-server) echo '{"archived":"false","disabled":false}'; exit ;;
        */formula/wrongtype.json) echo '{"disabled":false,"deprecated":null}'; exit ;;
        */repos/golang/tools|*/formula/invalid.json) echo 'not JSON'; exit ;;
        */repos/pre-commit/pre-commit|*/formula/offline.json) exit 22 ;;
        */formula/disabled.json) echo '{"disabled":true,"deprecated":false}'; exit ;;
        */formula/deprecated.json) echo '{"disabled":false,"deprecated":true}'; exit ;;
    esac
fi
echo "$healthy"
CURL
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH" GITHUB_TOKEN='' GITHUB_API_URL=https://example.invalid HOMEBREW_FORMULA_API_URL=https://example.invalid/formula
MODE=success "$repo/scripts/check-dependency-eol.sh" > "$tmp/out"
grep -Fxq 'All dependency lifecycle checks passed.' "$tmp/out"
status=0
MODE=failure "$repo/scripts/check-dependency-eol.sh" > "$tmp/out" 2>&1 || status=$?
test "$status" -eq 1
for expected in 'Homebrew/install is archived' 'Homebrew/brew is disabled' \
    'Invalid lifecycle metadata for mason-org/mason-registry' 'Invalid lifecycle metadata for golang/tools' \
    'Could not read GitHub repository metadata: pre-commit/pre-commit' \
    'disabled is disabled' 'deprecated is deprecated' 'Invalid lifecycle metadata for missing' \
    'Invalid lifecycle metadata for LuaLS/lua-language-server' 'Invalid lifecycle metadata for wrongtype' \
    'Invalid lifecycle metadata for invalid' 'Could not read Homebrew formula metadata: offline'; do
    grep -Fq "ERROR: $expected" "$tmp/out"
done
grep -Fxq 'OK: healthy' "$tmp/out"
for name in hook shell-plugin lazy.nvim nvim-plugin action; do
    grep -Fxq "OK: example/$name" "$tmp/out"
done
