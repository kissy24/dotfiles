"""Print the installed Brewfile roots only after checking removal is possible."""
import subprocess
import sys

from install_bottles import roots


def brew_lines(*args):
    return subprocess.check_output(["brew", *args], text=True).splitlines()


def main():
    installed = set(brew_lines("list", "--formula", "-1"))
    packages = [name for name in roots() if name in installed]
    if not packages:
        return
    pinned = set(brew_lines("list", "--pinned")) & set(packages)
    if pinned:
        sys.exit("Cannot remove pinned formulae: " + ", ".join(sorted(pinned)))
    # Older supported Homebrew versions do not implement uninstall --dry-run.
    for name in packages:
        dependents = set(brew_lines("uses", "--installed", "--formula", name)) - set(packages)
        dependents.update(brew_lines("uses", "--installed", "--cask", name))
        if dependents:
            sys.exit(f"Cannot remove {name}; required by: " + ", ".join(sorted(dependents)))
    print("\n".join(packages))


if __name__ == "__main__":
    main()
