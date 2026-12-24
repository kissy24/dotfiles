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
EOF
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

create_symlinks() {
    local repo_root=$1 target_home=$2 force=$3 legacy_root=${4:-}
    local path source_path src dest parent link backup

    echo "Creating symlinks..."
    while read -r path source_path; do
        src="$repo_root/$source_path"
        dest="$target_home/$path"
        case "$path" in
            .config/gh/config.yml|.config/lazygit/config.yml)
                parent=${path%/*}
                if ! has_symlink_parent "$target_home" "$parent"; then
                    migrate_service_directory "$repo_root" "$target_home/$parent" "$src" "$parent" checkout || return
                    if [ -n "$legacy_root" ]; then
                        migrate_service_directory "$legacy_root" "$target_home/$parent" "$src" "$parent" snapshot || return
                    fi
                fi
                ;;
        esac
        if has_symlink_parent "$target_home" "$path"; then
            echo "- Skipping path below a directory link: $dest"
            continue
        fi
        link=''
        if [ -L "$dest" ]; then
            link=$(readlink "$dest") || return
        fi
        [ "$link" != "$src" ] || { echo "- Link already exists: $dest"; continue; }
        backup=''
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            if [ "$force" -ne 1 ] && [ "$link" != "$repo_root/$path" ] &&
                { [ -z "$legacy_root" ] || { [ "$link" != "$legacy_root/$path" ] && [ "$link" != "$legacy_root/$source_path" ]; }; }; then
                echo "- Skipping existing path: $dest (use --force to replace)"
                continue
            fi
            backup=$(move_to_backup "$dest") || return
            echo "- Backed up: $dest -> $backup"
        fi
        mkdir -p "$(dirname "$dest")" || return
        echo "- Creating link: $dest -> $src"
        if ! ln -s "$src" "$dest"; then
            if [ -n "$backup" ] && [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
                mv "$backup" "$dest" && rmdir "${backup%/*}"
            fi
            return 1
        fi
    done < <(managed_dotfile_links)
}

remove_symlinks() {
    local repo_root=$1 target_home=$2
    local path source_path dest link

    echo "Removing managed symlinks..."
    while read -r path source_path; do
        dest="$target_home/$path"
        if has_symlink_parent "$target_home" "$path"; then
            echo "- Skipping path below a directory link: $dest"
            continue
        fi
        if [ -L "$dest" ]; then
            link=$(readlink "$dest") || return
            if [ "$link" = "$repo_root/$path" ] || [ "$link" = "$repo_root/$source_path" ]; then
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
    local repo_root=$1 target_home=$2 force=$3
    local data_home=${XDG_DATA_HOME:-$target_home/.local/share}
    create_symlinks "$repo_root" "$target_home" "$force" "$data_home/dotfiles/current" || return
    echo "Configuration links point to checkout: $repo_root"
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
