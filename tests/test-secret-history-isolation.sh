#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/clear-git-env.sh
source "$root/clear-git-env.sh"
caller=$(mktemp -d)
trap 'rm -rf "$caller"' EXIT
git -C "$caller" init -q
git -C "$caller" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false commit -qm original --allow-empty
printf 'keep staged\n' > "$caller/staged"
git -C "$caller" add staged
head=$(git -C "$caller" rev-parse HEAD)
cp "$caller/.git/config" "$caller/config.before"
cp "$caller/.git/index" "$caller/index.before"
GIT_DIR="$caller/.git" GIT_WORK_TREE="$caller" GIT_INDEX_FILE="$caller/.git/index" \
    "$root/test-secret-history.sh"
cmp "$caller/.git/config" "$caller/config.before"
cmp "$caller/.git/index" "$caller/index.before"
test "$(git -C "$caller" rev-parse HEAD)" = "$head"
