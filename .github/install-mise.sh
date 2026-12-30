#!/bin/bash
# Disposable CI runners only. Verify the release before its first invocation.
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] && [ -n "${RUNNER_TEMP:-}" ] || exit 1
release=v2026.12.18
case "$(uname -sm)" in
    "Darwin arm64") platform=macos-arm64; digest=3ba40da0d135d35a5c32813a5cbea054ef42ff3b9b9051a93fa90bd541f75ac6 ;;
    "Linux x86_64") platform=linux-x64; digest=a893a2fe6f59886986587b6aaa982cd0d7f978eba68b30a5e0959ad564183438 ;;
    *) echo "Unsupported CI runner: $(uname -sm)" >&2; exit 1 ;;
esac
binary="$HOME/.local/bin/mise"
mkdir -p "$HOME/.local/bin"
if [ -e "$binary" ] || [ -L "$binary" ]; then
    mv "$binary" "$RUNNER_TEMP/preinstalled-mise"
fi
download=$(mktemp "$RUNNER_TEMP/mise.XXXXXX")
curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    "https://github.com/jdx/mise/releases/download/$release/mise-$release-$platform" --output "$download"
printf '%s  %s\n' "$digest" "$download" | shasum -a 256 -c -
install -m 755 "$download" "$binary"
