"""Print the managed state compared across consecutive full setups on a disposable runner."""
import hashlib
import json
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
home = Path.home()
data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")


def command(*args):
    return subprocess.check_output(args, cwd=root, text=True).strip()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


managed = command("bash", "-c", 'source scripts/lib/dotfiles.sh; managed_dotfile_paths').splitlines()
links = {}
for name in managed:
    dest = home / name
    links[name] = os.readlink(dest)
    if not dest.samefile(root / name):
        raise ValueError(f"{dest} points outside the expected checkout path")
backups = sorted(str(item.relative_to(home)) for name in managed + [".config/gh"]
                 for item in (home / name).parent.glob(Path(name).name + ".backup-*"))

hooks_dir = Path(command("git", "rev-parse", "--git-path", "hooks"))
hooks = {p.name: (digest(p), p.stat().st_mode) for p in (root / hooks_dir).iterdir() if p.is_file()}
lock = root / ".config/nvim/lazy-lock.json"
lazy = data / os.environ.get("NVIM_APPNAME", "nvim") / "lazy"
plugins = {p.name: command("git", "-C", p, "rev-parse", "HEAD") for p in lazy.iterdir() if (p / ".git").exists()}
for name, spec in json.loads(lock.read_bytes()).items():
    if plugins.get(name) != spec["commit"]:
        raise ValueError(f"{name} differs from its lock")
sheldon = Path(os.environ.get("SHELDON_DATA_DIR") or data / "sheldon")
shell_plugins = {str(p.parent.relative_to(sheldon)): command("git", "-C", p.parent, "rev-parse", "HEAD")
                 for p in (sheldon / "repos").rglob(".git")}
if not shell_plugins:
    raise ValueError("Missing installed Sheldon plugins")

lsp = data / "dotfiles-lsp"
native = lsp / "native/current"
servers = [native / path for path in ("lua/bin/lua-language-server", "marksman", "gopls")]
servers.extend(sorted((lsp / "node_modules/.bin").iterdir()))
print(json.dumps({
    "links": links, "backups": backups, "hooks": hooks,
    "nvim_lock": digest(lock), "nvim_heads": plugins, "sheldon_heads": shell_plugins,
    "native_current": os.readlink(native),
    "native_releases": sorted(p.name for p in native.parent.iterdir()),
    "lsp": {str(p.relative_to(lsp)): [str(p.resolve(strict=True)), digest(p)] for p in servers},
    "bun_lock": digest(lsp / "bun.lock"), "bun_manifest": digest(lsp / "package.json"),
}, sort_keys=True, indent=2))
