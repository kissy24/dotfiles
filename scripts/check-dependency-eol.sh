#!/bin/bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
GITHUB_API_URL=${GITHUB_API_URL:-https://api.github.com}
HOMEBREW_FORMULA_API_URL=${HOMEBREW_FORMULA_API_URL:-https://formulae.brew.sh/api/formula}
HOMEBREW_CASK_API_URL=${HOMEBREW_CASK_API_URL:-https://formulae.brew.sh/api/cask}

TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT

failures=0

fetch() {
    local url=$1
    shift
    curl --fail --silent --show-error --location --retry 3 "$@" "$url"
}

check_fields() {
    local name=$1 response=$2
    shift 2
    if ! printf '%s' "$response" | python3 -c '
import json, sys
name, *fields = sys.argv[1:]
try:
    data = json.load(sys.stdin)
    if not isinstance(data, dict) or any(type(data.get(key)) is not bool for key in fields):
        raise ValueError("expected boolean fields " + ", ".join(fields))
except ValueError as err:
    sys.exit(f"ERROR: Invalid lifecycle metadata for {name}: {err}")
flags = [key for key in fields if data[key]]
if flags:
    sys.exit(f"ERROR: {name} is " + ", ".join(flags))
print(f"OK: {name}")
' "$name" "$@"; then
        failures=$((failures + 1))
    fi
}

collect_github_repositories() {
    {
        # These upstreams are used through their package managers.
        printf '%s\n' Homebrew/install Homebrew/brew pre-commit/pre-commit LuaLS/lua-language-server artempyanykh/marksman golang/tools mason-org/mason-registry raphamorim/rio
        sed -nE "s/^[[:space:]]*[{'\"]?[[:space:]]*['\"]([[:alnum:]_.-]+\/[[:alnum:]_.-]+)['\"].*/\1/p" \
            "$REPO_ROOT"/.config/nvim/lua/plugins/*.lua
        sed -nE 's/.*github[[:space:]]*=[[:space:]]*"([[:alnum:]_.-]+\/[[:alnum:]_.-]+)".*/\1/p' \
            "$REPO_ROOT/.config/sheldon/plugins.toml"
        sed -nE 's#.*https://github\.com/([[:alnum:]_.-]+/[[:alnum:]_.-]+)(\.git)?.*#\1#p' \
            "$REPO_ROOT/.pre-commit-config.yaml" \
            "$REPO_ROOT/.config/nvim/lua/base/lazy.lua"
        find "$REPO_ROOT/.github/workflows" -type f \( -name '*.yml' -o -name '*.yaml' \) \
            -exec sed -nE 's/.*uses:[[:space:]]*([[:alnum:]_.-]+\/[[:alnum:]_.-]+)@.*/\1/p' {} +
    } | sed 's/\.git$//' | sort -u
}

check_github_repositories() {
    local repositories_file=$TMP_ROOT/github-repositories.txt
    local repository response
    local -a headers=(
        --header "Accept: application/vnd.github+json"
        --header "X-GitHub-Api-Version: 2022-11-28"
    )

    collect_github_repositories > "$repositories_file"
    if [[ -n ${GITHUB_TOKEN:-} ]]; then
        headers+=(--header "Authorization: Bearer $GITHUB_TOKEN")
    fi

    echo "Checking GitHub dependency repositories..."
    while IFS= read -r repository; do
        [[ -n $repository ]] || continue
        if ! response=$(fetch "$GITHUB_API_URL/repos/$repository" "${headers[@]}"); then
            echo "ERROR: Could not read GitHub repository metadata: $repository" >&2
            failures=$((failures + 1))
            continue
        fi

        check_fields "$repository" "$response" archived disabled
    done < "$repositories_file"
}

check_homebrew_packages() {
    local directive=$1 type=$2 api_url=$3
    local packages_file=$TMP_ROOT/$directive
    local package response

    sed -nE "s/^[[:space:]]*$directive \"([^\"]+)\".*/\\1/p" "$REPO_ROOT/Brewfile" | sort -u > "$packages_file"
    echo "Checking Homebrew $type lifecycle metadata..."
    while IFS= read -r package; do
        [[ -n $package ]] || continue
        if ! response=$(fetch "$api_url/$package.json"); then
            echo "ERROR: Could not read Homebrew $type metadata: $package" >&2
            failures=$((failures + 1))
            continue
        fi

        check_fields "$package" "$response" disabled deprecated
    done < "$packages_file"
}

check_github_repositories
check_homebrew_packages brew formula "$HOMEBREW_FORMULA_API_URL"
check_homebrew_packages cask cask "$HOMEBREW_CASK_API_URL"

if (( failures > 0 )); then
    echo "Dependency EOL check failed with $failures error(s)." >&2
    exit 1
fi

echo "All dependency lifecycle checks passed."
