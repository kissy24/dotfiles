#!/bin/bash
# Shared by setup, uninstall, and isolated filesystem tests.

move_to_backup() {
    local dest=$1 backup_dir
    backup_dir=$(mktemp -d "${dest}.backup-$(date +%Y%m%d-%H%M%S).XXXXXX") || return
    if ! mv "$dest" "$backup_dir/original"; then
        rmdir "$backup_dir"
        return 1
    fi
    printf '%s\n' "$backup_dir/original"
}

backup_path() {
    local dest=$1 backup
    backup=$(move_to_backup "$dest") || return
    echo "- Backed up: $dest -> $backup"
}

# Each row gives the home destination followed by its checkout source.
managed_dotfile_links() {
    cat <<'EOF'
.zshrc config/zsh/.zshrc
.zshenv config/zsh/.zshenv
.local/bin/pkgupd bin/pkgupd
.config/herdr/config.toml config/herdr/config.toml
.config/nvim config/nvim
.config/rio/config.toml config/rio/config.toml
.config/lazygit/config.yml config/lazygit/config.yml
.config/gh/config.yml config/gh/config.yml
.config/mise/config.toml config/mise/config.toml
.config/mise/conf.d/dev.toml config/mise/dev.toml
EOF
}

# mise follows XDG_CONFIG_HOME. Keep the other links at their existing paths.
mise_config_home() {
    case "${XDG_CONFIG_HOME:-}" in
        /*) printf '%s\n' "${XDG_CONFIG_HOME%/}" ;;
        *) printf '%s\n' "$1/.config" ;;
    esac
}

# Do not mutate a managed leaf through a symlinked parent inside the target home.
has_symlink_parent() {
    local target_home=$1 path=$2 parent
    parent=${path%/*}
    [ "$parent" != "$path" ] || return 1
    while :; do
        [ ! -L "$target_home/$parent" ] || return 0
        case "$parent" in
            */*) parent=${parent%/*} ;;
            *) break ;;
        esac
    done
    return 1
}

# Only an exact link to this checkout enables the development profile.
managed_mise_dev_config() {
    local repo_root=$1 target_home=$2 config_home link_path=mise/conf.d/dev.toml
    local source="$repo_root/config/mise/dev.toml"
    config_home=$(mise_config_home "$target_home") || return
    if [ ! -L "$config_home" ] && ! has_symlink_parent "$config_home" "$link_path" &&
        [ -f "$source" ] && [ -L "$config_home/$link_path" ] &&
        [ "$(readlink "$config_home/$link_path")" = "$source" ]; then
        printf '%s\n' "$source"
    fi
}

migrate_service_directory() (
    local old_root=$1 dest=$2 src=$3 path=$4 kind=$5 stage backup
    local old_dir="$old_root/$path"
    [ -L "$dest" ] && [ "$(readlink "$dest")" = "$old_dir" ] || return 0
    if [ -L "$old_root/.config" ] || [ -L "$old_dir" ] ||
        { [ -e "$old_dir" ] && [ ! -d "$old_dir" ]; }; then
        echo "- Skipping unexpected legacy directory: $old_dir" >&2
        return 0
    fi
    if [ "$kind" = checkout ] && { [ -e "$old_dir/config.yml" ] || [ -L "$old_dir/config.yml" ]; }; then
        echo "Warning: Keeping $dest because $old_dir/config.yml contains local configuration." >&2
        return 0
    fi
    if [ -d "$old_dir" ] && ! python3 -I "$(dirname "${BASH_SOURCE[0]}")/../migrate-config.py" --check-service "$old_dir"; then
        echo "Warning: Keeping legacy directory link at $dest." >&2
        return 0
    fi
    stage=$(mktemp -d "${dest}.migration.XXXXXX") || return
    trap 'rm -rf "$stage"' EXIT
    # Keep service-local files and permissions when only config.yml is managed.
    if [ -d "$old_dir" ]; then
        cp -pR "$old_dir" "$stage/config" || return
    else
        mkdir "$stage/config" || return
    fi
    rm -f "$stage/config/config.yml" || return
    ln -s "$src" "$stage/config/config.yml" || return
    backup=$(move_to_backup "$dest") || return
    if ! mv "$stage/config" "$dest"; then
        if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
            mv "$backup" "$dest" && rmdir "${backup%/*}"
        fi
        return 1
    fi
    echo "- Migrated legacy directory link: $dest (original: $backup)"
)

apply_mise_dotfile() {
    local repo_root=$1 target_home=$2 dest=$3 src=$4 status=0
    HOME="$target_home" dotfiles_mise_config "$repo_root" "$repo_root/dotfiles.toml" '' dot apply "$dest" || status=$?
    if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
        [ "$status" -ne 0 ] || return 0
        rm "$dest" || return "$status"
    fi
    echo "Error: mise failed to deploy the expected link at $dest." >&2
    [ "$status" -ne 0 ] || status=1
    return "$status"
}

create_symlinks() {
    local repo_root=$1 target_home=$2 force=$3 legacy_root=${4:-} scope=${5:-all}
    local path source_path src dest parent link backup link_home link_path replace status

    echo "Creating symlinks..."
    while read -r path source_path; do
        src="$repo_root/$source_path"
        link_home=$target_home
        link_path=$path
        case "$path" in
            .config/mise/conf.d/dev.toml) [ "$scope" = mise-dev ] || continue ;;
            .config/mise/config.toml) [ "$scope" = all ] || [ "$scope" = mise ] || continue ;;
            *) [ "$scope" = all ] || [ "$scope" = other ] || continue ;;
        esac
        case "$path" in
            .config/mise/*)
                link_home=$(mise_config_home "$target_home")
                link_path=${path#.config/}
                ;;
        esac
        dest="$link_home/$link_path"
        case "$path" in
            .config/gh/config.yml|.config/lazygit/config.yml)
                parent=${path%/*}
                if [ ! -L "$target_home" ] && ! has_symlink_parent "$target_home" "$parent"; then
                    migrate_service_directory "$repo_root" "$target_home/$parent" "$src" "$parent" checkout || return
                    if [ -n "$legacy_root" ]; then
                        migrate_service_directory "$legacy_root" "$target_home/$parent" "$src" "$parent" snapshot || return
                    fi
                fi
                ;;
        esac
        if [ -L "$link_home" ] || has_symlink_parent "$link_home" "$link_path"; then
            echo "- Skipping path below a directory link: $dest"
            continue
        fi
        link=''
        if [ -L "$dest" ]; then
            link=$(readlink "$dest") || return
        fi
        [ "$link" != "$src" ] || { echo "- Link already exists: $dest"; continue; }
        mkdir -p "$(dirname "$dest")" || return
        backup=''
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            replace=$force
            if [ "$scope" != mise-dev ]; then
                case "$link" in
                    "$repo_root/$path") replace=1 ;;
                    "$legacy_root/$path"|"$legacy_root/$source_path")
                        [ -z "$legacy_root" ] || replace=1 ;;
                esac
            fi
            if [ "$replace" -ne 1 ]; then
                echo "- Skipping existing path: $dest (use --force to replace)"
                continue
            fi
            backup=$(move_to_backup "$dest") || return
            echo "- Backed up: $dest -> $backup"
        fi
        echo "- Creating link: $dest -> $src"
        status=0
        if [ "$scope" = other ]; then
            apply_mise_dotfile "$repo_root" "$target_home" "$dest" "$src" || status=$?
        else
            ln -s "$src" "$dest" || status=$?
        fi
        if [ "$status" -ne 0 ]; then
            if [ -n "$backup" ]; then
                if [ ! -e "$dest" ] && [ ! -L "$dest" ] && mv "$backup" "$dest"; then
                    rmdir "${backup%/*}" || return "$status"
                else
                    printf 'Error: Could not restore %s automatically. The original is at %s.\n' "$dest" "$backup" >&2
                    printf "Move any existing entry aside before restoring the original with \`mv %q %q\`.\n" "$backup" "$dest" >&2
                fi
            fi
            return "$status"
        fi
    done < <(managed_dotfile_links)
}

remove_symlinks() {
    local repo_root=$1 target_home=$2
    local path source_path dest link link_home link_path

    echo "Removing managed symlinks..."
    while read -r path source_path; do
        link_home=$target_home
        link_path=$path
        case "$path" in
            .config/mise/*)
                link_home=$(mise_config_home "$target_home")
                link_path=${path#.config/}
                ;;
        esac
        dest="$link_home/$link_path"
        if [ -L "$link_home" ] || has_symlink_parent "$link_home" "$link_path"; then
            echo "- Skipping path below a directory link: $dest"
            continue
        fi
        if [ -L "$dest" ]; then
            link=$(readlink "$dest") || return
            if [ "$link" = "$repo_root/$source_path" ] ||
                { [ "$path" != .config/mise/conf.d/dev.toml ] && [ "$link" = "$repo_root/$path" ]; }; then
                echo "- Removing link: $dest"
                rm "$dest" || return
                continue
            fi
        fi
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            echo "- Skipping unmanaged path: $dest"
        fi
    done < <(
        managed_dotfile_links
        printf '%s\n' '.config/gh .config/gh' '.config/lazygit .config/lazygit'
    )
}

# Retain parent directory links unless explicit migration runs before deployment.
deploy_dotfiles() {
    local repo_root=$1 target_home=$2 force=$3 scope=${4:-all}
    local data_home=${XDG_DATA_HOME:-$target_home/.local/share}
    create_symlinks "$repo_root" "$target_home" "$force" "$data_home/dotfiles/current" "$scope" || return
    echo "Configuration links point to checkout: $repo_root"
}

find_mise() {
    local binary resolved
    if [ -x "$HOME/.local/bin/mise" ] && [ -f "$HOME/.local/bin/mise" ]; then
        binary="$HOME/.local/bin/mise"
    else
        binary=$(type -P mise) || return
    fi
    case "$binary" in /*) ;; *) return 1 ;; esac
    resolved=$(/usr/bin/python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$binary") || return
    case "$resolved" in
        */Cellar/mise/*|*/Homebrew/*|*/.linuxbrew/*|*/homebrew/*) return 1 ;;
    esac
    printf '%s\n' "$binary"
}

check_mise_version() (
    local version
    cd / || return
    clear_mise_environment
    version=$("$1" --version) || return
    if ! /usr/bin/python3 -I -c '
import re, sys
m = re.match(r"^v?(\d+)\.(\d+)\.(\d+)(?:\s|$)", sys.argv[1])
sys.exit(m is None or tuple(map(int, m.groups())) < (2026, 12, 18))
' "$version"; then
        echo "Error: mise 2026.12.18 or later is required. Update $1 using its installation method." >&2
        return 1
    fi
)

install_mise() (
    local binary platform digest download bin_dir="$HOME/.local/bin"
    if binary=$(find_mise); then
        check_mise_version "$binary"
        return
    fi
    binary="$bin_dir/mise"
    if has_symlink_parent "$HOME" .local/bin/mise || [ -e "$binary" ] || [ -L "$binary" ]; then
        echo "Error: Cannot install mise safely at $binary. Move the existing entry aside, or add a standalone mise to PATH." >&2
        return 1
    fi
    # v2026.12.18 includes the fixes for GHSA-88vw-p7pp-r9v8 and GHSA-6mpx-394w-6p3x.
    local release=v2026.12.18
    case "$(uname -sm)" in
        "Darwin arm64") platform=macos-arm64; digest=3ba40da0d135d35a5c32813a5cbea054ef42ff3b9b9051a93fa90bd541f75ac6 ;;
        "Darwin x86_64") platform=macos-x64; digest=fbfcc5dd584f62c90809318b5a76efd66221f6cd752af9f4908ab193e01b2b2b ;;
        "Linux aarch64"|"Linux arm64") platform=linux-arm64; digest=e8588cfda7830a6970146e1de6d23dd4d8f5d8ad03c29555df485cec5ab64c67 ;;
        "Linux x86_64") platform=linux-x64; digest=a893a2fe6f59886986587b6aaa982cd0d7f978eba68b30a5e0959ad564183438 ;;
        *) echo "Error: No supported mise release for $(uname -sm)." >&2; return 1 ;;
    esac
    mkdir -p "$bin_dir" || return
    download=$(mktemp "$bin_dir/mise.download.XXXXXX") || return
    trap 'rm -f "$download"' EXIT
    curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        "https://github.com/jdx/mise/releases/download/$release/mise-$release-$platform" --output "$download" || return
    # os.link publishes the verified binary atomically and refuses to replace an existing path.
    /usr/bin/python3 -I -c '
from pathlib import Path
import hashlib, os, sys
src, digest, dest = sys.argv[1:]
if hashlib.sha256(Path(src).read_bytes()).hexdigest() != digest:
    sys.exit("Error: mise download SHA-256 mismatch.")
os.chmod(src, 0o755)
os.link(src, dest)
' "$download" "$digest" "$binary" || return
    check_mise_version "$binary"
)

clear_mise_environment() {
    local name
    for name in "${!MISE_@}"; do
        case "$name" in
            MISE_DATA_DIR|MISE_INSTALLS_DIR|MISE_CACHE_DIR|MISE_SHIMS_DIR|MISE_STATE_DIR) ;;
            *) unset "$name" ;;
        esac
    done
    unset "${!__MISE_@}"
}

# Keep mise operations independent of the caller's project and user/system configuration.
dotfiles_mise_config() (
    local repo_root=$1 global_config=$2 system_config=$3 binary
    shift 3
    if [[ $global_config != /* || ( -n "$system_config" && $system_config != /* ) ]]; then
        echo "Error: Expected absolute mise config paths for $repo_root." >&2
        return 1
    fi
    binary=$(find_mise) || { echo "Error: Standalone mise was not found. Run ./setup.sh." >&2; return 1; }
    clear_mise_environment
    cd / || return
    export MISE_CEILING_PATHS=/ MISE_CONFIG_DIR=/dev/null MISE_SYSTEM_CONFIG_DIR=/dev/null
    export MISE_GLOBAL_CONFIG_FILE="$global_config"
    export MISE_SYSTEM_CONFIG_FILE="${system_config:-/dev/null/config.toml}"
    "$binary" "$@"
)

dotfiles_mise_with_dev_config() {
    local repo_root=$1 dev_config=$2
    shift 2
    dotfiles_mise_config "$repo_root" "$repo_root/config/mise/config.toml" "$dev_config" "$@"
}

dotfiles_mise() {
    local repo_root=$1 dev_config
    shift
    dev_config=$(managed_mise_dev_config "$repo_root" "$HOME") || return
    dotfiles_mise_with_dev_config "$repo_root" "$dev_config" "$@"
}

activate_dotfiles_mise_path() {
    local tool_paths tool_dir prefix=''
    tool_paths=$(dotfiles_mise "$1" bin-paths) || return
    while IFS= read -r tool_dir; do
        [ -n "$tool_dir" ] || continue
        prefix="$prefix$tool_dir:"
    done <<< "$tool_paths"
    export PATH="$prefix$HOME/.local/bin:$PATH"
}

require_dotfiles_tool() {
    local repo_root=$1 tool=$2 expected actual
    if expected=$(dotfiles_mise "$repo_root" which "$tool") &&
        actual=$(type -P "$tool") &&
        [ "$(type -t "$tool")" = file ] &&
        [ -x "$expected" ] && [ "$actual" -ef "$expected" ]; then
        return 0
    fi
    printf 'Error: %s did not resolve to the checkout-managed mise tool. Run ./setup.sh to install it and check your PATH.\n' "$tool" >&2
    return 1
}

dotfiles_cask_candidates() {
    local repo_root=$1 desired_state=$2 status
    status=$(dotfiles_mise "$repo_root" bootstrap packages status --json) || return
    /usr/bin/python3 -I -c '
import json, re, sys
desired = sys.argv[1]
casks = json.load(sys.stdin)["brew-cask"]
if casks.get("available") is not True:
    sys.exit("Error: The mise Cask manager is unavailable.")
names = set()
for item in casks["packages"]:
    name, state = item["package"], item["state"]
    if not re.fullmatch(r"[a-z0-9][a-z0-9_.+-]*", name) or name in names:
        sys.exit("Error: Unexpected Cask name.")
    names.add(name)
    if state not in {"installed", "missing", "skipped"}:
        sys.exit("{}: {}".format(name, item.get("reason", state)))
    if state != desired:
        continue
    owner = item.get("managed_by")
    if state == "missing" and owner is None:
        print(name)
    elif state == "installed" and owner == "mise":
        version = item["installed_version"]
        if not re.fullmatch(r"\S+", version):
            sys.exit("Error: Unexpected installed Cask version.")
        print(name, version)
' "$desired_state" <<< "$status"
}

dotfiles_caskroom_conflict() {
    local token=$1 state=$2 path arm_path="/opt/homebrew/Caskroom/$1"
    # mise uses /opt/homebrew for Casks on both architectures. Intel
    # Homebrew (including under Rosetta) can also have a separate record.
    if [ "$state" = installed ]; then
        arm_path="$arm_path/.metadata"
    fi
    for path in "$arm_path" "/usr/local/Caskroom/$token"; do
        if [ -e "$path" ] || [ -L "$path" ]; then
            printf 'Skipping %s because a conflicting Caskroom entry exists at %s.\n' "$token" "$path" >&2
            return 0
        fi
    done
    return 1
}

install_dotfiles_casks() {
    local repo_root=$1 candidates token path
    local -a packages=()
    [ "$(uname -s)" = Darwin ] || return 0
    candidates=$(dotfiles_cask_candidates "$repo_root" missing) || return
    while IFS= read -r token; do
        [ -n "$token" ] || continue
        if dotfiles_caskroom_conflict "$token" missing; then continue; fi
        # These targets can exist without any cask receipt. Leave them in place.
        case "$token" in
            rio)
                for path in /Applications/rio.app "$HOME/Applications/rio.app" \
                    /opt/homebrew/bin/rio /usr/local/bin/rio "$HOME/.terminfo/72/rio"; do
                    if [ -e "$path" ] || [ -L "$path" ]; then
                        echo "Skipping Rio because an unmanaged target exists at $path." >&2
                        continue 2
                    fi
                done
                ;;
            font-udev-gothic-nf)
                for path in "$HOME"/Library/Fonts/UDEVGothic*NF* /Library/Fonts/UDEVGothic*NF*; do
                    if [ -e "$path" ] || [ -L "$path" ]; then
                        echo "Skipping the UDEV Gothic font because an unmanaged font exists at $path." >&2
                        continue 2
                    fi
                done
                ;;
        esac
        packages+=("brew-cask:$token")
    done <<< "$candidates"
    if [ "${#packages[@]}" -gt 0 ]; then
        dotfiles_mise "$repo_root" bootstrap packages apply --manager brew-cask --yes "${packages[@]}"
    fi
}

# Check before generating a candidate and again when installing it.
check_bun_destination() {
    local repo_root=$1 force=$2 lsp_dir=$3
    local file
    if [ -L "$lsp_dir" ] || [ -L "$lsp_dir/node_modules" ]; then
        echo "Error: Refusing to install LSPs through a symlink in $lsp_dir." >&2
        return 1
    fi
    for file in "$lsp_dir" "$lsp_dir/node_modules"; do
        if [ -e "$file" ] && [ ! -d "$file" ]; then
            echo "Error: Expected a directory at $file." >&2
            return 1
        fi
    done
    for file in package.json bun.lock bunfig.toml; do
        if [ -L "$lsp_dir/$file" ] || { [ -e "$lsp_dir/$file" ] && [ ! -f "$lsp_dir/$file" ]; }; then
            echo "Error: Expected a regular file at $lsp_dir/$file." >&2
            return 1
        fi
    done
    if [ -f "$lsp_dir/bunfig.toml" ] &&
        ! cmp -s "$repo_root/packages/bun-lsp/bunfig.toml" "$lsp_dir/bunfig.toml"; then
        if [ "$force" -ne 1 ]; then
            echo "Error: Keeping the existing $lsp_dir/bunfig.toml. Move it aside or use ./setup.sh --force to back it up and replace it." >&2
            return 1
        fi
        backup_path "$lsp_dir/bunfig.toml"
    fi
}

install_bun_language_servers() {
    local repo_root=$1 force=$2
    local lsp_dir="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles-lsp"
    check_bun_destination "$repo_root" "$force" "$lsp_dir" || return
    mkdir -p "$lsp_dir" || return
    cp "$repo_root/packages/bun-lsp/"{package.json,bun.lock,bunfig.toml} "$lsp_dir/" || return
    (cd "$lsp_dir" && bun install --frozen-lockfile --ignore-scripts)
}
