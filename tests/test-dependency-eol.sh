#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$tmp/bin" "$repo/scripts" "$repo/.github/workflows" \
    "$repo/config/mise" "$repo/config/nvim/lua/"{base,plugins}
cp "$root/scripts/check-dependency-eol.sh" "$repo/scripts/"
printf '  - repo: https://github.com/example/hook\n' > "$repo/.pre-commit-config.yaml"
printf 'local lazyrepo = "https://github.com/example/lazy.nvim.git"\n' > "$repo/config/nvim/lua/base/lazy.lua"
printf '    "example/nvim-plugin",\n' > "$repo/config/nvim/lua/plugins/test.lua"
printf '  - uses: example/action@deadbeef\n' > "$repo/.github/workflows/test.yml"
printf '[tool_alias]\nherdr = "aqua:herdrdev/herdr"\n' > "$repo/config/mise/config.toml"
{
    printf '[bootstrap.packages]\n'
    for name in disabled deprecated missing invalid wrongtype offline; do
        printf '"brew-cask:cask-%s" = { os = "macos" }\n' "$name"
    done
    printf '"brew-cask:rio" = { os = "macos" }\n'
} > "$repo/mise.toml"
printf '[tool_alias]\nosv-scanner = "aqua:example/dev-cli"\n' > "$repo/mise.dev.toml"
cat > "$tmp/bin/curl" <<'CURL'
#!/bin/bash
url=${!#}
printf '%s\n' "$url" >> "$CURL_LOG"
case "$url" in
    */repos/*) healthy='{"archived":false,"disabled":false}' ;;
    https://example.invalid/cask/*) healthy='{"disabled":false,"deprecated":false}' ;;
    *) exit 3 ;;
esac
if [ "$MODE" = failure ]; then
    case "$url" in
        */repos/jdx/mise) echo '{"archived":true,"disabled":false}'; exit ;;
        */repos/herdrdev/herdr) echo '{"archived":false,"disabled":true}'; exit ;;
        */repos/example/dev-cli) echo '{"archived":true,"disabled":false}'; exit ;;
        */repos/mason-org/mason-registry) echo '{}'; exit ;;
        */repos/LuaLS/lua-language-server) echo '{"archived":"false","disabled":false}'; exit ;;
        */repos/golang/tools) echo 'not JSON'; exit ;;
        */repos/pre-commit/pre-commit) exit 22 ;;
        */cask/cask-disabled.json) echo '{"disabled":true,"deprecated":false}'; exit ;;
        */cask/cask-deprecated.json) echo '{"disabled":false,"deprecated":true}'; exit ;;
        */cask/cask-missing.json) echo '{"disabled":false}'; exit ;;
        */cask/cask-invalid.json) echo 'not JSON'; exit ;;
        */cask/cask-wrongtype.json) echo '{"disabled":0,"deprecated":false}'; exit ;;
        */cask/cask-offline.json) exit 22 ;;
    esac
fi
echo "$healthy"
CURL
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH" GITHUB_TOKEN='' GITHUB_API_URL=https://example.invalid CURL_LOG="$tmp/requests"
export HOMEBREW_CASK_API_URL=https://example.invalid/cask
MODE=success "$repo/scripts/check-dependency-eol.sh" > "$tmp/out"
grep -Fxq 'All dependency lifecycle checks passed.' "$tmp/out"
grep -Fxq 'OK: rio' "$tmp/out"
grep -Fxq 'OK: raphamorim/rio' "$tmp/out"
grep -Fxq 'OK: yuru7/udev-gothic' "$tmp/out"
grep -Fxq 'OK: astral-sh/python-build-standalone' "$tmp/out"
grep -Fxq 'OK: jdx/mise' "$tmp/out"
grep -Fxq 'OK: herdrdev/herdr' "$tmp/out"
grep -Fxq 'OK: example/dev-cli' "$tmp/out"
if grep -Eq '/formula/|/repos/Homebrew/(brew|install)$' "$CURL_LOG"; then
    echo 'Dependency audit still requests Homebrew Formula or Homebrew runtime metadata.' >&2
    exit 1
fi
status=0
MODE=failure "$repo/scripts/check-dependency-eol.sh" > "$tmp/out" 2>&1 || status=$?
test "$status" -eq 1
for expected in 'jdx/mise is archived' 'herdrdev/herdr is disabled' 'example/dev-cli is archived' \
    'Invalid lifecycle metadata for mason-org/mason-registry' 'Invalid lifecycle metadata for golang/tools' \
    'Could not read GitHub repository metadata: pre-commit/pre-commit' \
    'Invalid lifecycle metadata for LuaLS/lua-language-server' \
    'cask-disabled is disabled' 'cask-deprecated is deprecated' 'Invalid lifecycle metadata for cask-missing' \
    'Invalid lifecycle metadata for cask-invalid' 'Invalid lifecycle metadata for cask-wrongtype' \
    'Could not read Homebrew cask metadata: cask-offline'; do
    grep -Fq "ERROR: $expected" "$tmp/out"
done
grep -Fxq 'OK: rio' "$tmp/out"
for name in hook lazy.nvim nvim-plugin action; do
    grep -Fxq "OK: example/$name" "$tmp/out"
done
