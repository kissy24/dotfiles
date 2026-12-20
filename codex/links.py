"""Codex用の設定リンクを配備・解除する。"""

import argparse
import os
from pathlib import Path
import sys
import tempfile


# 旧版は作業ディレクトリの論理パスでリンクを作成していた。
INVOKED_FROM = Path(__file__).absolute().parent
SOURCE = INVOKED_FROM.resolve()
FILES = (
    "config.toml",
    "AGENTS.md",
    "agents/analyst.toml",
    "agents/validator.toml",
    "agents/implementer.toml",
    "agents/tester.toml",
    "agents/reviewer.toml",
    "agents/security-reviewer.toml",
)
LEGACY_EXECUTOR = "agents/executor.toml"


def check_home(home):
    if not home.is_absolute() or ".." in home.parts:
        raise ValueError("CODEX_HOME は .. を含まない絶対パスにしてください。")
    if home.is_symlink() or (home.exists() and not home.is_dir()):
        raise ValueError(f"実ディレクトリを指定してください: {home}")

    # 大文字小文字を区別しないファイルシステムでも、同一の実体を検出する。
    target = home.resolve()
    if (any(p.exists() and p.samefile(SOURCE) for p in (target, *target.parents))
            or target.exists() and any(p.samefile(target) for p in SOURCE.parents)):
        raise ValueError("CODEX_HOME と設定元のディレクトリが重なっています。")


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    commands = parser.add_subparsers(dest="action", required=True)
    setup = commands.add_parser("setup", allow_abbrev=False, description="Codexの設定リンクを作成します。")
    setup.add_argument("--force", action="store_true", help="既存設定を退避して置き換える")
    commands.add_parser("uninstall", description="この設定元へのリンクだけを解除します。")
    args = parser.parse_args()
    home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
    check_home(home)
    agents = home / "agents"
    skip_agents = agents.is_symlink() or (agents.exists() and not agents.is_dir())
    if skip_agents:
        if args.action == "setup":
            raise ValueError(f"実ディレクトリを指定してください: {agents}")
        print(f"管理外のため配下のリンク解除をスキップ: {agents}")
    if args.action == "setup":
        for name in FILES:
            src = SOURCE / name
            if not src.is_file() or src.is_symlink() or src.parent.is_symlink():
                raise ValueError(f"設定元の通常ファイルが見つかりません: {src}")

    for name in (*FILES, LEGACY_EXECUTOR):
        src, dest = SOURCE / name, home / name
        if skip_agents and dest.parent == agents:
            continue
        managed = dest.is_symlink() and os.readlink(dest) in (str(src), str(INVOKED_FROM / name))
        if args.action == "uninstall" or name == LEGACY_EXECUTOR:
            if managed:
                dest.unlink()
                print(f"解除: {dest}")
            continue
        if managed:
            continue
        dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        if dest.is_symlink() or dest.exists():
            if not args.force:
                print(f"既存の設定を保持: {dest}")
                continue
            backup = Path(tempfile.mkdtemp(prefix=dest.name + ".backup-", dir=str(dest.parent))) / "original"
            dest.rename(backup)
            print(f"退避: {dest} → {backup}")
        dest.symlink_to(src)
        print(f"作成: {dest} → {src}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError) as error:
        sys.exit(f"エラー: {error}")
