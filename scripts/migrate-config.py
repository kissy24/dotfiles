"""Move the old checkout config and check service directories before copying."""
import datetime
import os
from pathlib import Path
import stat
import sys
import tempfile


def report_external_links(source):
    for directory, dirs, files in os.walk(source):
        directory = Path(directory)
        for name in dirs + files:
            path = directory / name
            if not path.is_symlink():
                continue
            value = Path(os.readlink(path))
            target = Path(os.path.normpath(directory / value))
            points_inside = target == source or source in target.parents
            # Moving the directory can change either reference.
            if (value.is_absolute() and points_inside) or (not value.is_absolute() and not points_inside):
                print(f"Warning: Check the link .config/{path.relative_to(source)} after migration"
                      f" (target: {value}).", file=sys.stderr)


def fail_walk(error):
    raise error


def check_service(source):
    source = source.resolve(strict=True)
    for directory, dirs, files in os.walk(source, onerror=fail_walk):
        for name in dirs + files:
            path = Path(directory) / name
            mode = path.lstat().st_mode
            if stat.S_ISLNK(mode):
                value = Path(os.readlink(path))
                if not value.is_absolute():
                    target = path.parent / value
                    locations = (Path(os.path.normpath(target)), target.resolve())
                    if any(location != source and source not in location.parents for location in locations):
                        raise ValueError(f"Relative link points outside the legacy directory: {path}")
            elif not (stat.S_ISDIR(mode) or stat.S_ISREG(mode)):
                raise ValueError(f"Special file in the legacy directory: {path}")


def migrate(repo_root, target_home):
    source = repo_root.resolve() / ".config"
    destination = target_home / ".config"
    if not destination.is_symlink():
        return

    value = os.readlink(destination)
    link_target = destination.parent / value
    if link_target.name != source.name or link_target.parent.resolve() != source.parent:
        raise ValueError(f"{destination} does not point to {source}.")

    try:
        source_stat = source.lstat()
    except FileNotFoundError:
        # Git can remove the last tracked file and its parent before migration.
        source_stat = None
    if source_stat is not None:
        if not stat.S_ISDIR(source_stat.st_mode):
            raise ValueError(f"{source} must be a real directory.")
        if source_stat.st_dev != destination.parent.stat().st_dev:
            raise ValueError(f"{source} and {destination.parent} are on different filesystems.")
        report_external_links(source)

    if not destination.is_symlink() or os.readlink(destination) != value:
        raise ValueError(f"{destination} changed during migration. Stop applications and retry.")
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = Path(tempfile.mkdtemp(prefix=f".config.backup-{stamp}.", dir=destination.parent))
    original = backup / "original"
    try:
        os.rename(destination, original)
        try:
            if os.path.lexists(destination):
                raise FileExistsError(f"{destination} was recreated during migration.")
            if source_stat is None:
                destination.mkdir(mode=0o700)
            else:
                os.rename(source, destination)
        except OSError:
            # Leave a concurrently created destination alone and keep the backup for recovery.
            if not os.path.lexists(destination):
                os.rename(original, destination)
            raise
    except OSError:
        if not os.path.lexists(original):
            backup.rmdir()
        else:
            print(f"- Original link retained at {original}", file=sys.stderr)
            print(f"- Stop applications using {destination}, move any conflicting path aside, "
                  f"move {original} back to {destination}, and rerun the migration.", file=sys.stderr)
        raise
    print(f"- Backed up legacy .config link: {original}")
    print(f"- Migrated legacy .config directory link: {destination}")


if __name__ == "__main__":
    if sys.argv[1] == "--check-service":
        try:
            check_service(Path(sys.argv[2]))
        except (OSError, RuntimeError, ValueError) as error:
            sys.exit(f"Warning: {error}")
    else:
        try:
            migrate(*(Path(arg).absolute() for arg in sys.argv[1:]))
        except (OSError, RuntimeError, ValueError) as error:
            sys.exit(f"Error: .config migration aborted: {error}")
