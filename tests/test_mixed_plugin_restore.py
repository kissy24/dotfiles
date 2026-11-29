"""Restore a stale installed plugin alongside a missing one, using local Git remotes."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def run_fixture(tmp):
    data_home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    lazy = data_home / os.environ.get("NVIM_APPNAME", "nvim") / "lazy/lazy.nvim"
    config = tmp / "repo/.config/nvim"
    dest = tmp / "data/nvim/lazy"
    config.mkdir(parents=True)
    dest.mkdir(parents=True)
    scripts = tmp / "repo/scripts"
    scripts.mkdir()
    for name in ("run-nvim-check.sh", "restore-plugins.sh", "verify-nvim-lock.lua"):
        shutil.copy2(ROOT / "scripts" / name, scripts)
    env = dict(os.environ, HOME=str(tmp), XDG_CONFIG_HOME=str(config.parent),
               XDG_DATA_HOME=str(tmp / "data"), XDG_STATE_HOME=str(tmp / "state"),
               XDG_CACHE_HOME=str(tmp / "cache"), NVIM_APPNAME="nvim", GIT_ALLOW_PROTOCOL="file",
               GIT_CONFIG_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0")

    def git(directory, *args):
        return subprocess.check_output(["git", "-C", directory, "-c", "user.name=test",
                                        "-c", "user.email=test@example.org", *args], env=env, text=True).strip()

    lock = {}
    specs = []
    for name in ("lazy.nvim", "existing", "missing"):
        remote = tmp / "remotes" / name
        remote.mkdir(parents=True)
        if name == "lazy.nvim":
            shutil.copytree(lazy, remote, dirs_exist_ok=True, ignore=shutil.ignore_patterns(".git"))
        git(remote, "init", "-q", "-b", "main")
        git(remote, "add", "-A")
        git(remote, "commit", "-qm", "initial", "--allow-empty")
        if name == "lazy.nvim":
            env.update(GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0=f"url.{remote.as_uri()}.insteadOf",
                       GIT_CONFIG_VALUE_0="https://github.com/folke/lazy.nvim.git")
        if name != "missing":
            git(dest, "clone", "-q", remote.as_uri(), name)
        if name == "lazy.nvim":
            git(dest / name, "remote", "set-url", "origin", env["GIT_CONFIG_VALUE_0"])
        if name == "existing":
            git(remote, "commit", "-qm", "pinned revision", "--allow-empty")
        lock[name] = dict(branch="main", commit=git(remote, "rev-parse", "HEAD"))
        if name != "lazy.nvim":
            specs.append('{ name = "%s", url = "%s", lazy = true }' % (name, remote.as_uri()))
    (config / "lua/plugins").mkdir(parents=True)
    (config / "lua/plugins/init.lua").write_text("return {" + ", ".join(specs) + "}")
    shutil.copy2(ROOT / ".config/nvim/lua/base/lazy.lua", config / "init.lua")
    lockfile = config / "lazy-lock.json"
    expected = json.dumps(lock)
    lockfile.write_text(expected)
    subprocess.run([scripts / "restore-plugins.sh"], env=env, cwd=tmp, check=True)
    assert lockfile.read_text() == expected
    for name, spec in lock.items():
        assert git(dest / name, "rev-parse", "HEAD") == spec["commit"]

    lock["existing"]["commit"] = "1" * 40
    expected = json.dumps(lock)
    lockfile.write_text(expected)
    result = subprocess.run([scripts / "restore-plugins.sh"], env=env, cwd=tmp, capture_output=True)
    assert result.returncode != 0
    assert lockfile.read_text() == expected


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temp:
        run_fixture(Path(temp))
