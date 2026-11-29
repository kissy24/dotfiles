"""Deploy the Windows copy and retain its ownership record in the WSL distro."""
import datetime
import fcntl
import hashlib
import os
from pathlib import Path
import sys
import tempfile


def replace_file(path, contents):
    with tempfile.TemporaryDirectory(dir=path.parent) as stage:
        temp = Path(stage) / "new"
        temp.write_bytes(contents)
        os.replace(temp, path)


def configure(action, source, dest):
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "dotfiles/wsl"
    key = hashlib.sha256(os.fsencode(dest)).hexdigest()
    receipt = state / key
    if action == "remove" and not state.is_dir():
        return
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state / "deploy.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        contents = dest.read_bytes() if not dest.is_symlink() and dest.is_file() else None
        installed_digest = receipt.read_text() if receipt.is_file() else None
        current_digest = hashlib.sha256(contents).hexdigest() if contents is not None else None
        if installed_digest != current_digest:
            receipt.unlink(missing_ok=True)
        if action == "remove":
            if installed_digest is not None and installed_digest == current_digest:
                dest.unlink()
                print(f"- Removed managed Windows config: {dest}")
            else:
                print(f"- Keeping unmanaged Windows config: {dest}")
            receipt.unlink(missing_ok=True)
            return

        managed = source.read_bytes()
        if contents == managed:
            print(f"- Windows config already present: {dest}")
            return
        if dest.exists() or dest.is_symlink():
            if action != "1":
                print(f"- Skipping existing Windows config: {dest} (use --force to replace)")
                return
            stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
            backup = Path(tempfile.mkdtemp(dir=dest.parent, prefix=f"{dest.name}.backup-{stamp}.")) / "original"
            dest.rename(backup)
            print(f"- Backed up: {dest} -> {backup}")
        dest.parent.mkdir(parents=True, exist_ok=True)
        receipt.unlink(missing_ok=True)
        replace_file(dest, managed)
        replace_file(receipt, hashlib.sha256(managed).hexdigest().encode())
        print(f"- Installed Windows config: {dest}")
        print("  Run 'wsl.exe --shutdown' from PowerShell after setup to apply it.")


if __name__ == "__main__":
    configure(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]).absolute())
