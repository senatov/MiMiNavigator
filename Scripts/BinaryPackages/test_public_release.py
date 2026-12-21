"""Run the release package gates against disposable git remotes and offline assets."""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from source import ROOT


class PublicReleaseTests(unittest.TestCase):
    def command(self, *cmd, cwd=None, fail=False):
        result = subprocess.run(cmd, cwd=cwd or self.root, env=self.env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.assertEqual(result.returncode == 0, not fail, result.stdout)
        return result.stdout.strip()

    def script(self, name, body):
        path = self.root / name
        path.write_text('#!/bin/zsh\nset -euo pipefail\n' + body)
        path.chmod(0o755)

    def setUp(self):
        fixture = tempfile.TemporaryDirectory()
        self.addCleanup(fixture.cleanup)
        base = Path(fixture.name)
        self.root = base / 'app'
        self.private = self.root / 'Packages'
        self.private.mkdir(parents=True)
        self.env = dict(PATH=f'{base}/bin:/usr/bin:/bin:/usr/sbin:/sbin', HOME=str(base),
                        GIT_CONFIG_NOSYSTEM='1', GIT_ALLOW_PROTOCOL='file', FIXTURE=str(base),
                        GIT_AUTHOR_NAME='test', GIT_COMMITTER_NAME='test',
                        GIT_AUTHOR_EMAIL='test@example.invalid', GIT_COMMITTER_EMAIL='test@example.invalid')
        (base / 'bin').mkdir()
        for folder in (self.root, self.private):
            remote = base / (folder.name + '.git')
            self.command('git', 'init', '--bare', str(remote))
            self.command('git', 'init', '-b', 'master', cwd=folder)
            self.command('git', 'remote', 'add', 'origin', str(remote), cwd=folder)
        self.script('../bin/git', '''
if [[ "$1" == remote && "${2:-}" == get-url ]]; then
    if [[ "${PWD:t}" == Packages ]]; then print https://github.com/senatov/MiMiKits.git
    else print https://github.com/senatov/MiMiNavigator.git; fi
else
    exec /usr/bin/git "$@"
fi
''')
        self.script('../bin/curl', '''
if [[ -f "$FIXTURE/offline" ]]; then exit 22; fi
name=${${@[-1]}:t}
cp "$FIXTURE/assets/$name" "${@[-2]}"
''')
        self.script('../bin/gh', '''
case "$2" in
    view)
        if [[ ! -d "$FIXTURE/assets" ]]; then print -u2 'release not found'; exit 1; fi
        print '{"isDraft":false,"isPrerelease":false}' ;;
    create)
        [[ ! -e "$FIXTURE/assets" ]]
        mkdir "$FIXTURE/assets"
        for file in "$@"; do
            if [[ -f "$file" ]]; then cp "$file" "$FIXTURE/assets/"; fi
        done ;;
    *) exit 5 ;;
esac
''')
        scripts = self.root / 'Scripts'
        (scripts / 'BinaryPackages').mkdir(parents=True)
        for file in ['release_kits.zsh', 'check_repositories.zsh', 'check_release_packages.zsh',
                     'BinaryPackages/public_release.py', 'BinaryPackages/check_release.py',
                     'BinaryPackages/source.py', 'BinaryPackages/configure.py']:
            shutil.copyfile(ROOT / 'Scripts' / file, scripts / file)
        self.script('Scripts/git_cleanup.zsh', 'print cleanup >> "$FIXTURE/history"\n')
        self.script('Scripts/verify_binary_packages.zsh', 'print verify >> "$FIXTURE/history"\n')
        self.script('Scripts/rebuild_private_kits.zsh', '''
[[ "$1" == --release-sync ]]
print rebuild >> "$FIXTURE/history"
PYTHONPATH=Scripts/BinaryPackages python3 - <<'PYTHON'
import json
from configure import OUT
from source import ROOT, pinned_revision, archive_set_id
graph = {p.parent.name: [] for p in (ROOT / 'Packages').glob('*/Package.swift')}
assets = OUT / 'artifacts'
assets.mkdir(parents=True, exist_ok=True)
for kit in graph:
    (assets / (kit + '.xcframework.zip')).write_text(kit + pinned_revision())
(OUT / 'dependencies.json').write_text(json.dumps(graph))
info = dict(sourceRevision=pinned_revision(), modules=list(graph), releaseID=archive_set_id(assets, graph))
(assets / 'build-info.json').write_text(json.dumps(info))
PYTHON
''')
        (self.root / '.gitignore').write_text('Packages/\nbuild/\n__pycache__/\n')
        project = Path('MiMiNavigator.xcodeproj/project.pbxproj')
        (self.root / project.parent).mkdir()
        shutil.copyfile(ROOT / project, self.root / project)
        for file in self.command('git', 'ls-files', 'BinaryPackages', cwd=ROOT).splitlines():
            if not file.endswith(('Package.swift', 'MiMiKits.revision', 'Dependencies.swift', 'LICENSE.md')):
                continue
            dest = self.root / file
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / file, dest)
            if dest.name == 'Package.swift':
                pkg = self.private / dest.parent.name
                pkg.mkdir()
                (pkg / 'Package.swift').touch()
        self.command('git', 'add', '.', cwd=self.private)
        self.command('git', 'commit', '-m', 'base', cwd=self.private)
        self.command('git', 'push', 'origin', 'master', cwd=self.private)
        revision = self.command('git', 'rev-parse', 'HEAD', cwd=self.private)
        for pin in ['Scripts/BinaryPackages/MiMiKits.revision', 'BinaryPackages/MiMiKits.revision']:
            (self.root / pin).write_text(revision + '\n')
        self.command('git', 'add', '.')
        self.command('git', 'commit', '-m', 'base')
        self.command('git', 'push', 'origin', 'master')
        self.command('git', 'tag', 'v1.0.0.0')
        (self.private / 'ArchiveKit/Package.swift').write_text('updated')
        self.command('git', 'add', 'ArchiveKit', cwd=self.private)

    def gate(self, action='prepare_release_kits', fail=False):
        return self.command('zsh', '-c', '''
set -euo pipefail
source Scripts/release_kits.zsh
HEAD_SHA=$(git rev-parse HEAD)
CURRENT_BRANCH=master TAG=v1.0.0.0 VERSION=1.0.0.0 EXISTING_APP_RELEASE=false
''' + action, fail=fail)

    def test_staged_inputs_publish_and_verify(self):
        self.gate()
        revision = self.command('git', 'rev-parse', 'HEAD', cwd=self.private)
        self.assertEqual(revision, self.command('git', 'rev-parse', 'origin/master', cwd=self.private))
        for pin in ['Scripts/BinaryPackages/MiMiKits.revision', 'BinaryPackages/MiMiKits.revision']:
            self.assertEqual(self.command('git', 'show', 'HEAD:' + pin), revision)
        self.assertEqual(self.command('git', 'rev-parse', 'HEAD'), self.command('git', 'rev-list', '-1', 'v1.0.0.0'))
        self.assertEqual(self.command('git', 'rev-parse', 'HEAD'), self.command('git', 'rev-parse', 'origin/master'))
        self.gate('verify_public_kits')
        self.gate()
        self.command('git', 'push', 'origin', 'refs/tags/v1.0.0.0')
        self.gate('verify_published_source')
        self.command('git', 'commit', '--allow-empty', '-m', 'new app commit')
        self.assertIn('does not match', self.gate('verify_published_source', fail=True))
        assets = self.root.parent / 'assets'
        self.assertEqual(len(list(assets.iterdir())), 13)
        (assets / 'ArchiveKit.xcframework.zip').write_text('damaged')
        self.assertIn('Checksum mismatch', self.gate('verify_public_kits', fail=True))
        info = assets / 'build-info.json'
        info.write_text(json.dumps(dict(json.loads(info.read_text()), sourceRevision='0' * 40)))
        self.assertIn('metadata mismatch', self.gate('verify_public_kits', fail=True))

    def test_retry_after_network_and_commit_failures(self):
        old = self.command('git', 'rev-parse', 'HEAD')
        offline = self.root.parent / 'offline'
        offline.touch()
        self.assertIn('curl', self.gate(fail=True))
        self.assertTrue((self.root.parent / 'assets').is_dir())
        self.assertEqual(self.command('git', 'status', '--porcelain'), '')
        offline.unlink()
        self.script('.git/hooks/pre-commit', 'exit 1\n')
        self.assertIn('commit', self.gate(fail=True))
        self.assertEqual(self.command('git', 'rev-parse', 'HEAD'), old)
        self.assertEqual(self.command('git', 'status', '--porcelain'), '')
        (self.root / '.git/hooks/pre-commit').unlink()
        self.assertIn('Reusing kits-', self.gate())
        self.assertEqual((self.root.parent / 'history').read_text().count('rebuild'), 1)

    def test_local_only_never_publishes(self):
        self.command('git', 'restore', '--staged', '--worktree', 'ArchiveKit', cwd=self.private)
        self.env['MIMI_RELEASE_LOCAL_ONLY'] = '1'
        self.gate()
        self.assertFalse((self.root.parent / 'assets').exists())
        self.assertFalse((self.root.parent / 'history').exists())

    def test_late_private_change_blocks_upload(self):
        self.gate()
        (self.private / 'unreviewed').touch()
        self.assertIn('pending changes', self.gate('verify_public_kits', fail=True))

    def test_refuse_unreviewed_or_local_inputs(self):
        (self.private / 'unreviewed').touch()
        self.assertIn('Review private changes', self.gate(fail=True))
        self.env['MIMI_RELEASE_LOCAL_KITS'] = '1'
        self.assertIn('Local kits cannot be published', self.gate(fail=True))
        self.assertFalse((self.root.parent / 'assets').exists())
        self.assertEqual(self.command('git', 'rev-parse', 'HEAD', cwd=self.private),
                         self.command('git', 'rev-parse', 'origin/master', cwd=self.private))


if __name__ == '__main__':
    unittest.main()
