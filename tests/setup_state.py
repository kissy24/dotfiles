"""Print the managed state compared across consecutive full setups on a disposable runner."""
import hashlib
import json
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
home = Path.home()
data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
config_home = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
if not config_home.is_absolute():
    config_home = home / ".config"


def command(*args):
    return subprocess.check_output(args, cwd=root, text=True).strip()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


managed = (root / "tests/fixtures/dotfile-links.txt").read_text().splitlines()
links = {}
destinations = [
    (config_home / "mise/config.toml" if dest == ".config/mise/config.toml" else home / dest, root / source)
    for dest, source in (row.split() for row in managed)
]
destinations.append((config_home / "mise/conf.d/dev.toml", root / "config/mise/dev.toml"))
for dest, source in destinations:
    links[str(dest)] = os.readlink(dest)
    if not dest.samefile(source):
        raise ValueError(f"{dest} points outside the expected checkout path")
backups = sorted(str(item) for dest, _ in destinations
                 for item in dest.parent.glob(dest.name + ".backup-*"))

hooks_dir = Path(command("git", "rev-parse", "--git-path", "hooks"))
hooks = {name: digest(root / hooks_dir / name) for name in ("pre-commit", "commit-msg")}
if not all(os.access(root / hooks_dir / name, os.X_OK) for name in hooks):
    raise ValueError("Git hooks are not executable")
lock = root / "config/nvim/lazy-lock.json"
nvim = data / os.environ.get("NVIM_APPNAME", "nvim")
lazy = nvim / "lazy"
plugins = {p.name: command("git", "-C", p, "rev-parse", "HEAD") for p in lazy.iterdir() if (p / ".git").exists()}
for name, spec in json.loads(lock.read_bytes()).items():
    if plugins.get(name) != spec["commit"]:
        raise ValueError(f"{name} differs from its lock")

lsp = data / "dotfiles-lsp"
mason = nvim / "mason"
mason_servers = {}
for name in ("lua-language-server", "marksman", "gopls"):
    entry = mason / "bin" / name
    if not os.access(entry, os.X_OK):
        raise ValueError(f"Mason executable missing: {entry}")
    receipt = mason / "packages" / name / "mason-receipt.json"
    mason_servers[name] = [digest(receipt), receipt.stat().st_mtime_ns]
bun_files = ["package.json", "bun.lock", "bunfig.toml"]
for name in bun_files:
    if (lsp / name).read_bytes() != (root / "packages/bun-lsp" / name).read_bytes():
        raise ValueError(f"Bun applied a different {name}")
if (lsp / "node_modules/.bin/typescript-language-server").exists():
    raise ValueError("Bun unexpectedly installed the TypeScript language server")

print(json.dumps({
    "links": links, "backups": backups, "hooks": hooks,
    "nvim_heads": plugins, "mason_receipts": mason_servers,
    "mise_version": command("mise", "--version"),
    "mise_tools": json.loads(command("mise", "ls", "--global", "--installed", "--json")),
}, sort_keys=True, indent=2))
