#!/usr/bin/env python3
"""Check opt-in migration and preservation of parent links and live runtime state."""
from contextlib import ExitStack
import hashlib
import os
from pathlib import Path
import shutil
import socket
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / 'scripts/lib/dotfiles.sh'


def signature(root):
    result = {}
    for directory, dirs, files in os.walk(root, followlinks=False):
        if Path(directory) == root and ".git" in dirs:
            dirs.remove(".git")
        for name in dirs + files:
            item = Path(directory) / name
            mode = item.lstat().st_mode
            content = None
            if item.is_symlink():
                content = os.readlink(item)
            elif stat.S_ISREG(mode):
                content = hashlib.sha256(item.read_bytes()).hexdigest()
            result[str(item.relative_to(root))] = (mode, content)
    return result


class ParentLinkTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='dotfiles-parent-links-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.repo = self.root / 'repo with spaces'
        self.home = self.root / 'home with spaces'
        self.repo.mkdir()
        self.home.mkdir()
        self.links = [
            line.split() for line in (ROOT / 'tests/fixtures/dotfile-links.txt').read_text().splitlines()
        ]
        self.scripts = self.repo / 'scripts'
        (self.scripts / 'lib').mkdir(parents=True)
        for script in ('deploy-config.sh', 'migrate-config.py', 'lib/dotfiles.sh'):
            shutil.copy2(ROOT / 'scripts' / script, self.scripts / script)
        for dest, name in self.links:
            path = self.repo / name
            if dest == '.config/nvim':
                path /= 'init.txt'
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('committed config\n')
        self.legacy = self.repo / '.config'
        for name in ('gh/hosts.yml', 'personal/settings.json', 'herdr/runtime.log',
                     'herdr-app/state.json', 'raycast/settings.json'):
            path = self.legacy / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('private fixture\n')
            path.chmod(0o600)
        (self.legacy / 'personal').chmod(0o700)
        (self.legacy / 'personal/relative').symlink_to('settings.json')
        self.data = self.home / 'data'

    def run_command(self, *args):
        env = dict(os.environ, HOME=str(self.home), XDG_DATA_HOME=str(self.data), PYTHONDONTWRITEBYTECODE='1')
        env.pop('CODEX_HOME', None)
        env.pop('XDG_CONFIG_HOME', None)
        return subprocess.run(args, env=env, text=True, capture_output=True)

    def shell(self, function, force=0):
        arguments = [str(self.repo), str(self.home)]
        if function != 'remove_symlinks':
            arguments.append(str(force))
        return self.run_command('bash', '-c', 'set -euo pipefail; source "$1"; shift; "$@"',
                                '_', str(LIB), function, *arguments)

    def deploy(self, *args):
        return self.run_command(self.scripts / 'deploy-config.sh', *args)

    def assert_success(self, result):
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_absolute_trailing_and_relative_links_with_and_without_force(self):
        for spelling in ('absolute', 'trailing', 'relative'):
            for force in (0, 1):
                with self.subTest(spelling=spelling, force=force):
                    self.home = self.root / (spelling + str(force))
                    self.home.mkdir()
                    self.data = self.home / 'data'
                    source = self.legacy
                    value = str(source)
                    if spelling == 'trailing':
                        value += '/'
                    elif spelling == 'relative':
                        value = os.path.relpath(source, self.home)
                    destination = self.home / '.config'
                    destination.symlink_to(value)
                    before = signature(self.repo)
                    self.assert_success(self.shell('deploy_dotfiles', force))
                    self.assertTrue(destination.is_symlink())
                    self.assertEqual(os.readlink(destination), value)
                    self.assertEqual(signature(self.repo), before)
                    self.assertFalse(self.data.exists())
                    self.assertEqual(list(self.home.glob('.config.backup-*')), [])
                    for dest, name in self.links:
                        if dest.startswith('.config/'):
                            self.assertFalse((self.home / dest).is_symlink())
                        else:
                            self.assertTrue((self.home / dest).samefile(self.repo / name))
                    self.assert_success(self.shell('deploy_dotfiles', force))
                    self.assertEqual(signature(self.repo), before)
                    self.assert_success(self.shell('remove_symlinks'))
                    self.assertTrue(destination.is_symlink())
                    self.assertEqual(signature(self.repo), before)

    def test_unmigrated_uninstall_does_not_write_through_parent(self):
        (self.home / '.config').symlink_to(str(self.repo / '.config') + '/')
        (self.legacy / 'herdr/config.toml').symlink_to(self.repo / 'config/nvim/init.txt')
        before = signature(self.repo)
        self.assert_success(self.shell('remove_symlinks'))
        self.assertEqual(signature(self.repo), before)
        self.assertTrue((self.home / '.config').is_symlink())

    def test_unrelated_and_nested_parent_links_are_never_followed(self):
        for parent in ('.config', '.config/herdr', '.config/rio', '.config/gh', '.config/lazygit', '.local/bin'):
            with self.subTest(parent=parent):
                self.home = self.root / parent.replace('/', '_')
                self.home.mkdir()
                external = self.root / ('external' + parent.replace('/', '_'))
                external.mkdir()
                (external / 'sentinel').write_text('unmanaged\n')
                target = self.home / parent
                target.parent.mkdir(parents=True, exist_ok=True)
                target.symlink_to(external)
                before = signature(external)
                self.assert_success(self.shell('create_symlinks', force=1))
                self.assert_success(self.shell('remove_symlinks'))
                self.assertEqual(signature(external), before)
                self.assertTrue(target.is_symlink())

    def legacy_service_directories(self):
        directories = [self.legacy / service for service in ('gh', 'lazygit')]
        for directory in directories:
            directory.mkdir(exist_ok=True)
        return directories

    def assert_service_migrations_skipped(self, directories):
        config_home = self.home / '.config'
        config_home.mkdir()
        for directory in directories:
            (config_home / directory.name).symlink_to(directory)

        before = signature(self.repo)
        self.assert_success(self.deploy())
        for directory in directories:
            with self.subTest(service=directory.name):
                destination = config_home / directory.name
                self.assertTrue(destination.is_symlink())
                self.assertEqual(os.readlink(destination), str(directory))
                self.assertEqual(list(config_home.glob(directory.name + '.*')), [])
        self.assertEqual(signature(self.repo), before)

    def test_service_migration_skips_outward_relative_links(self):
        directories = self.legacy_service_directories()
        private = self.repo / 'private'
        private.mkdir()
        (private / 'state.yml').write_text('private state\n')
        for directory in directories:
            (directory / 'state-link').symlink_to('../../private/state.yml')
        self.assert_service_migrations_skipped(directories)

    def test_service_migration_skips_fifo(self):
        directories = self.legacy_service_directories()
        for directory in directories:
            os.mkfifo(directory / 'state-pipe')
        self.assert_service_migrations_skipped(directories)

    def test_service_migration_skips_socket(self):
        directories = self.legacy_service_directories()
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(self.repo)
        with ExitStack() as stack:
            for directory in directories:
                service = stack.enter_context(socket.socket(socket.AF_UNIX, socket.SOCK_STREAM))
                service.bind(os.fspath((directory / 'state.sock').relative_to(self.repo)))
                service.listen()
            self.assert_service_migrations_skipped(directories)

    def test_service_migration_skips_recreated_checkout_config(self):
        directories = self.legacy_service_directories()
        for directory in directories:
            (directory / 'config.yml').write_text('personal config\n')
        self.assert_service_migrations_skipped(directories)

    def test_migration_refuses_unrelated_parent(self):
        external = self.root / 'unrelated'
        external.mkdir()
        (external / 'state').write_text('unmanaged\n')
        (self.home / '.config').symlink_to(external)
        before = {path: signature(path) for path in (external, self.home, self.repo)}
        result = self.deploy('--migrate-config')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        for path, expected in before.items():
            self.assertEqual(signature(path), expected)

    def test_migration_when_old_path_is_missing(self):
        shutil.rmtree(self.legacy)
        destination = self.home / '.config'
        destination.symlink_to(self.legacy)
        self.assert_success(self.deploy('--migrate-config'))
        self.assertFalse(destination.is_symlink())
        for dest, name in self.links:
            self.assertEqual(os.readlink(self.home / dest), str(self.repo / name))

    def test_migration_preserves_edited_managed_leaf(self):
        dest = self.home / '.config'
        value = os.path.relpath(self.legacy, self.home) + '/'
        dest.symlink_to(value)
        old_config = self.legacy / 'herdr/config.toml'
        old_config.write_text('local settings\n')
        old_config.chmod(0o600)
        self.assert_success(self.deploy('--migrate-config'))
        self.assertFalse(dest.is_symlink())
        self.assertFalse((dest / 'herdr/config.toml').is_symlink())
        self.assertEqual((dest / 'herdr/config.toml').read_text(), 'local settings\n')
        self.assertEqual(stat.S_IMODE((dest / 'herdr/config.toml').stat().st_mode), 0o600)
        self.assertEqual(os.readlink(next(self.home.glob('.config.backup-*')) / 'original'), value)
        self.assertEqual((self.repo / 'config/herdr/config.toml').read_text(), 'committed config\n')

    @unittest.skipIf(os.geteuid() == 0, 'permission denial requires an unprivileged user')
    def test_failed_parent_move_restores_link_and_source(self):
        destination = self.home / '.config'
        destination.symlink_to(self.legacy)
        before_home = signature(self.home)
        before_repo = signature(self.repo)
        mode = stat.S_IMODE(self.repo.stat().st_mode)
        self.repo.chmod(0o555)
        try:
            result = self.deploy('--migrate-config')
        finally:
            self.repo.chmod(mode)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(signature(self.home), before_home)
        self.assertEqual(signature(self.repo), before_repo)
        self.assert_success(self.deploy('--migrate-config'))

    def test_live_runtime_survives_deploy_and_uninstall(self):
        destination = self.home / '.config'
        destination.symlink_to(self.legacy)
        herdr = self.legacy / 'herdr'
        (herdr / 'sessions/test').mkdir(parents=True)
        os.mkfifo(herdr / 'runtime-pipe')
        self.addCleanup(os.chdir, Path.cwd())
        # Keep socket paths short enough for macOS, but resolve through ~/.config.
        os.chdir(self.home)
        with ExitStack() as stack:
            endpoints = []
            for path in (Path('.config/herdr/herdr.sock'), Path('.config/herdr/sessions/test/herdr.sock')):
                service = stack.enter_context(socket.socket(socket.AF_UNIX, socket.SOCK_STREAM))
                service.bind(os.fspath(path))
                service.listen(2)
                service.settimeout(3)
                client = stack.enter_context(socket.socket(socket.AF_UNIX, socket.SOCK_STREAM))
                client.settimeout(3)
                client.connect(os.fspath(path))
                peer, _ = service.accept()
                stack.enter_context(peer)
                peer.settimeout(3)
                endpoints.append((path, path.stat(), service, client, peer))
            log = stack.enter_context((herdr / 'runtime.log').open('a'))

            before = signature(self.legacy)
            self.assert_success(self.deploy('--migrate-config'))
            self.assertFalse(self.legacy.exists())
            migrated = signature(destination)
            for name, entry in before.items():
                self.assertEqual(migrated[name], entry)
            for dest, name in self.links:
                self.assertEqual(os.readlink(self.home / dest), str(self.repo / name))

            for step in ('migrate', 'deploy', 'uninstall'):
                with self.subTest(step=step):
                    if step == 'deploy':
                        self.assert_success(self.deploy())
                    elif step == 'uninstall':
                        self.assert_success(self.shell('remove_symlinks'))
                    for path, endpoint, service, client, peer in endpoints:
                        after = path.stat()
                        self.assertEqual((after.st_dev, after.st_ino), (endpoint.st_dev, endpoint.st_ino))
                        client.sendall(b'live')
                        self.assertEqual(peer.recv(4), b'live')
                        # Reconnection also uses the same listening endpoint.
                        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as reconnect:
                            reconnect.settimeout(3)
                            reconnect.connect(os.fspath(path))
                            accepted, _ = service.accept()
                            accepted.close()
                    log.write('still writing\n')
                    log.flush()
                    self.assertIn('still writing', (destination / 'herdr/runtime.log').read_text())
                    # Atomic state replacement and new session files stay visible.
                    state = destination / 'herdr/session.tmp'
                    state.write_text(step)
                    state.replace(destination / 'herdr/session.json')
                    self.assertEqual((destination / 'herdr/session.json').read_text(), step)
                    self.assertEqual(stat.S_IMODE((destination / 'herdr/runtime.log').stat().st_mode), 0o600)
                    self.assertTrue(stat.S_ISFIFO((destination / 'herdr/runtime-pipe').stat().st_mode))
                    self.assertFalse(destination.is_symlink())
                    self.assertEqual([os.readlink(item / 'original') for item in self.home.glob('.config.backup-*')],
                                     [str(self.legacy)])


if __name__ == '__main__':
    unittest.main()
