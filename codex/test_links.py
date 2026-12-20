"""一時コピーと仮のHOMEで、単独配備と設定ファイルを検査する。"""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import tomllib
import unittest


ROLES = ("analyst", "validator", "implementer", "tester", "reviewer", "security-reviewer")
LEGACY_ROLE = Path("agents/executor.toml")


class CodexLinks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.source = self.home / "standalone repo"
        shutil.copytree(Path(__file__).resolve().parent, self.source, symlinks=True)
        self.target = self.home / ".codex"

    def invoke(self, *args, target=None, remove=False, success=True, checkout=None):
        env = dict(os.environ, HOME=str(self.home), CODEX_HOME=str(target or ""))
        script = "uninstall.sh" if remove else "setup.sh"
        result = subprocess.run([(checkout or self.source) / script, *args], cwd=self.home, env=env,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, success, result.stderr)

    def test_standalone(self):
        self.invoke(remove=True)
        self.assertFalse(self.target.exists())
        self.invoke()
        self.invoke("--force")
        for name in ("config.toml", "AGENTS.md", *(f"agents/{role}.toml" for role in ROLES)):
            self.assertEqual(os.readlink(self.target / name), str(self.source / name))
        self.assertCountEqual(
            [path.name for path in (self.target / "agents").iterdir()],
            [f"{role}.toml" for role in ROLES],
        )
        self.assertFalse(list(self.target.rglob("*.backup-*")))
        config = tomllib.loads((self.target / "config.toml").read_text())
        self.assertEqual(config["model"], "gpt-6.3-astra")
        self.assertEqual(config["model_reasoning_effort"], "medium")
        agents = config["agents"]
        self.assertIs(agents["enabled"], True)
        self.assertEqual(agents["max_concurrent_threads_per_session"], 3)
        self.assertEqual(agents["default_subagent_model"], "gpt-6.2-sol")
        self.assertEqual(agents["default_subagent_reasoning_effort"], "medium")
        rules = (self.target / "AGENTS.md").read_text()
        for tier in ("T4", "R3", "S1"):
            self.assertIn(f"| {tier} | gpt-6.3-astra | medium |", rules)
        for tier in ("T5", "R4", "S2"):
            self.assertIn(f"| {tier} | gpt-6.3-astra | high |", rules)
        self.assertNotIn('agent_type="executor"', rules)
        for name in ROLES:
            role = tomllib.loads((self.target / "agents" / f"{name}.toml").read_text())
            self.assertEqual(role["name"], name)
            self.assertTrue(role["description"].strip() and role["developer_instructions"].strip())
            self.assertIn(f'agent_type="{name}"', rules)
        self.invoke(remove=True)
        self.assertEqual(list(self.target.rglob("*")), [self.target / "agents"])

    def test_existing_config_and_unrelated_files(self):
        target = self.home / "standalone repo-user"
        target.mkdir()
        config = target / "config.toml"
        config.write_text("personal")
        analyst = target / "agents/analyst.toml"
        analyst.parent.mkdir()
        personal_role = 'name = "personal-analyst"\n'
        analyst.write_text(personal_role)
        for name in ("auth.json", "history.jsonl"):
            (target / name).write_text("unmanaged")
        self.invoke(target=target)
        self.assertEqual(config.read_text(), "personal")
        self.assertEqual(analyst.read_text(), personal_role)
        self.invoke("--force", target=target)
        original, = target.glob("config.toml.backup-*/original")
        self.assertEqual(original.read_text(), "personal")
        self.assertTrue(config.samefile(self.source / "config.toml"))
        original_role, = analyst.parent.glob("analyst.toml.backup-*/original")
        self.assertEqual(original_role.read_text(), personal_role)
        self.assertEqual(os.readlink(analyst), str(self.source / "agents/analyst.toml"))
        config.unlink()
        config.symlink_to("unrelated")
        self.invoke(target=target, remove=True)
        self.assertEqual(os.readlink(config), "unrelated")
        self.assertFalse((target / "AGENTS.md").is_symlink())
        self.assertFalse(os.path.lexists(analyst))
        original_role.rename(analyst)
        self.assertEqual(analyst.read_text(), personal_role)
        for name in ("auth.json", "history.jsonl"):
            self.assertEqual((target / name).read_text(), "unmanaged")
        self.assertFalse(self.target.exists())

    def test_previous_checkout_alias(self):
        alias = self.home / "workspace link"
        alias.symlink_to(self.source)
        self.target.mkdir()
        legacy = self.target / "AGENTS.md"
        legacy.symlink_to(alias / "AGENTS.md")
        self.source = alias
        self.invoke("--force")
        self.assertEqual(os.readlink(legacy), str(alias / "AGENTS.md"))
        self.assertFalse(list(self.target.glob("*.backup-*")))
        self.invoke(remove=True)
        self.assertFalse(legacy.is_symlink())

    def test_removes_managed_legacy_links(self):
        previous_checkout = self.home / "previous checkout"
        previous_checkout.symlink_to(self.source)
        self.assertFalse(os.path.lexists(self.source / LEGACY_ROLE))
        for action, args, remove in (
            ("setup", (), False),
            ("force", ("--force",), False),
            ("uninstall", (), True),
        ):
            for checkout in (self.source, previous_checkout):
                with self.subTest(action=action, checkout=checkout):
                    target = self.home / f"{action}-{checkout.name}"
                    legacy = target / LEGACY_ROLE
                    legacy.parent.mkdir(parents=True)
                    legacy.symlink_to(checkout / LEGACY_ROLE)
                    self.assertFalse(legacy.exists())
                    self.invoke(*args, target=target, remove=remove, checkout=checkout)
                    self.assertFalse(os.path.lexists(legacy))
                    self.assertFalse(list(legacy.parent.glob("executor.toml.backup-*")))

    def test_keeps_unmanaged_legacy_entries(self):
        for kind, link in (
            ("file", None),
            ("unrelated", str(self.home / "other repo" / LEGACY_ROLE)),
            ("relative", f"../../{self.source.name}/{LEGACY_ROLE}"),
        ):
            with self.subTest(kind=kind):
                target = self.home / kind
                legacy = target / LEGACY_ROLE
                legacy.parent.mkdir(parents=True)
                if link is None:
                    legacy.write_text("personal")
                else:
                    legacy.symlink_to(link)
                for args, remove in (((), False), (("--force",), False), ((), True)):
                    self.invoke(*args, target=target, remove=remove)
                    if link is None:
                        self.assertEqual(legacy.read_text(), "personal")
                    else:
                        self.assertEqual(os.readlink(legacy), link)
                self.assertFalse(list(legacy.parent.glob("executor.toml.backup-*")))

    def test_unsafe_targets(self):
        external = self.home / "external"
        external.mkdir()
        self.target.symlink_to(external)
        for target in (str(self.target) + "/.", self.source, self.source / "nested",
                       self.home, self.home / "missing" / ".." / self.source.name):
            self.invoke("--force", target=target, success=False)
            self.invoke(target=target, remove=True, success=False)
        self.target.unlink()
        self.target.mkdir()
        (self.target / "agents").symlink_to(external)
        outside = external / "executor.toml"
        outside.symlink_to(self.source / LEGACY_ROLE)
        self.invoke("--force", success=False)
        self.assertEqual(list(external.iterdir()), [outside])
        self.assertEqual(os.readlink(outside), str(self.source / LEGACY_ROLE))
        for name in ("config.toml", "AGENTS.md"):
            (self.target / name).symlink_to(self.source / name)
        self.invoke(remove=True)
        for name in ("config.toml", "AGENTS.md"):
            self.assertFalse((self.target / name).is_symlink())
        self.assertTrue((self.target / "agents").is_symlink())
        self.assertEqual(list(external.iterdir()), [outside])
        self.assertEqual(os.readlink(outside), str(self.source / LEGACY_ROLE))
        self.assertFalse((self.home / "missing").exists())
        self.assertFalse((self.source / "nested").exists())
        self.assertFalse((self.source / "config.toml").is_symlink())

    def test_incomplete_source(self):
        (self.source / "agents/validator.toml").unlink()
        self.invoke("--force", success=False)
        self.assertFalse(self.target.exists())
        legacy = self.target / LEGACY_ROLE
        legacy.parent.mkdir(parents=True)
        legacy.symlink_to(self.source / LEGACY_ROLE)
        self.invoke("--force", success=False)
        self.assertEqual(list(self.target.rglob("*")), [legacy.parent, legacy])
        self.assertEqual(os.readlink(legacy), str(self.source / LEGACY_ROLE))
        self.invoke(remove=True)
        self.assertFalse(legacy.is_symlink())


if __name__ == "__main__":
    unittest.main()
