"""Synchronize private source, published artifacts and the app's committed wrappers."""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

from check_release import check_project, check_wrappers, modules, require
from configure import OUT, build_inputs, configure
from source import PIN, ROOT, archive_set_id, pinned_revision

PRIVATE = ROOT / 'Packages'
PUBLIC = ROOT / 'BinaryPackages'
PUBLIC_PIN = PUBLIC / PIN.name
REPO = 'senatov/MiMiNavigator'
ARTIFACTS = OUT / 'artifacts'


def run(*args, cwd=ROOT, capture=False):
    result = subprocess.run(args, cwd=cwd, check=True, text=True,
                            stdout=subprocess.PIPE if capture else None)
    if capture:
        return result.stdout.strip()


def git(*args, cwd=ROOT):
    return run('git', *args, cwd=cwd, capture=True)


def check_origin(folder, repo):
    allowed = {f'https://github.com/{repo}', f'git@github.com:{repo}', f'ssh://git@github.com/{repo}'}
    for options in [[], ['--push']]:
        urls = git('remote', 'get-url', *options, '--all', 'origin', cwd=folder).splitlines()
        require(len(urls) == 1 and urls[0].removesuffix('.git') in allowed, f'Unexpected origin for {repo}')


def remote_head(folder, branch):
    return git('ls-remote', '--exit-code', 'origin', f'refs/heads/{branch}', cwd=folder).split()[0]


def check_private(revision):
    require(git('rev-parse', 'HEAD', cwd=PRIVATE) == revision, 'Private HEAD changed.')
    require(not git('status', '--porcelain', cwd=PRIVATE), 'Private checkout has pending changes.')
    require(remote_head(PRIVATE, 'master') == revision, 'Private origin/master differs from release revision.')


def sync_private():
    require(git('branch', '--show-current', cwd=PRIVATE) == 'master', 'Release MiMiKits from master.')
    run('git', 'fetch', '--no-tags', 'origin', 'master', cwd=PRIVATE)
    run('git', 'merge-base', '--is-ancestor', 'FETCH_HEAD', 'HEAD', cwd=PRIVATE)
    run('git', 'merge-base', '--is-ancestor', pinned_revision(), 'HEAD', cwd=PRIVATE)
    require(not git('diff', '--name-only', cwd=PRIVATE)
            and not git('ls-files', '--others', '--exclude-standard', cwd=PRIVATE),
            'Review private changes and stage intended files with git -C Packages add -- <paths>.')
    staged = git('diff', '--cached', '--name-only', cwd=PRIVATE)
    if staged:
        print('[MiMiKits] Committing staged private changes:\n' + staged, flush=True)
        run('git', 'diff', '--cached', '--check', cwd=PRIVATE)
        run('zsh', 'Scripts/git_cleanup.zsh')
        run('git', 'commit', '-m', 'update: prepare staged private modules for the navigator release',
            '-m', 'record the reviewed package inputs before building the public binary distribution.',
            cwd=PRIVATE)
    revision = git('rev-parse', 'HEAD', cwd=PRIVATE)
    require(not git('status', '--porcelain', cwd=PRIVATE), 'MiMiKits changed during preparation.')
    if remote_head(PRIVATE, 'master') != revision:
        run('git', 'push', 'origin', f'{revision}:refs/heads/master', cwd=PRIVATE)
    check_private(revision)
    return revision


@contextmanager
def temporary_pin(revision):
    original = PIN.read_bytes()
    try:
        PIN.write_text(revision + '\n')
        yield
    finally:
        PIN.write_bytes(original)


def verify_assets(folder, revision, expected):
    tag, checksums = check_wrappers(folder, expected, False)
    wrappers = folder / 'BinaryPackages'
    require((wrappers / PIN.name).read_text().strip() == revision, 'Public pin mismatch.')
    with tempfile.TemporaryDirectory() as temp:
        dest = Path(temp)
        for name in ['build-info.json', 'LICENSE.md', *checksums]:
            url = f'https://github.com/{REPO}/releases/download/{tag}/{name}'
            run('curl', '-q', '--fail', '--silent', '--show-error', '--location', '--proto', '=https',
                '--retry', '3', '--max-time', '120', '--output', dest / name, url)
            content = (dest / name).read_bytes()
            if name == 'build-info.json':
                info = json.loads(content)
                require(info['sourceRevision'] == revision and 'kits-' + info['releaseID'] == tag
                        and sorted(info['modules']) == sorted(expected), 'Published build metadata mismatch.')
            elif name == 'LICENSE.md':
                require(content.strip(), 'Missing license text.')
            else:
                require(hashlib.sha256(content).hexdigest() == checksums[name], f'Checksum mismatch: {name}')
        require('kits-' + archive_set_id(dest, expected) == tag, 'Published archive set ID mismatch.')
    print(f'[MiMiKits] Verified {len(expected)} anonymous downloads for {tag} at {revision}.', flush=True)


def publish_assets(tag, expected, revision, target):
    files = [ARTIFACTS / f'{kit}.xcframework.zip' for kit in sorted(expected)]
    files += [ARTIFACTS / 'build-info.json', PUBLIC / 'LICENSE.md']
    require(all(p.is_file() and not p.is_symlink() for p in files), 'Missing or symlinked release asset.')
    view = subprocess.run(['gh', 'release', 'view', tag, '--repo', REPO, '--json', 'isDraft,isPrerelease'],
                          capture_output=True, text=True)
    if view.returncode == 0:
        state = json.loads(view.stdout)
        require(not state['isDraft'] and not state['isPrerelease'], f'Inspect incomplete release {tag}.')
        print(f'[MiMiKits] Reusing {tag} without overwriting assets.')
        return
    require('release not found' in view.stderr.lower() or 'http 404' in view.stderr.lower(),
            f'Cannot inspect {tag}: {view.stderr.strip()}')
    run('gh', 'release', 'create', tag, '--repo', REPO, '--target', target, '--latest=false',
        '--title', f'MiMiKits — {revision[:12]}', '--notes',
        f'{len(expected)} macOS arm64 XCFrameworks built from MiMiKits {revision}.', *files)


def update_wrappers(revision, expected, target, head):
    with tempfile.TemporaryDirectory() as temp:
        stage = Path(temp)
        project = Path('MiMiNavigator.xcodeproj/project.pbxproj')
        (stage / project.parent).mkdir()
        shutil.copyfile(ROOT / project, stage / project)
        with temporary_pin(revision):
            try:
                graph, tag = build_inputs()
            except (OSError, KeyError, ValueError, SystemExit):
                run('zsh', 'Scripts/rebuild_private_kits.zsh', '--release-sync')
                graph, tag = build_inputs()
            else:
                run('zsh', 'Scripts/verify_binary_packages.zsh')
            require(set(graph) == expected, 'Artifact graph differs from private package list.')
            configure(stage, False, graph, tag)
            check_wrappers(stage, expected, False)
        check_private(revision)
        require(git("rev-parse", "HEAD") == head, "App HEAD changed during rebuild.")
        publish_assets(tag, expected, revision, target)
        verify_assets(stage, revision, expected)
        paths = [PIN, PUBLIC_PIN] + [PUBLIC / kit / 'Package.swift' for kit in sorted(expected)]
        run('zsh', 'Scripts/git_cleanup.zsh')
        require(git('rev-parse', 'HEAD') == head and not git('status', '--porcelain'),
                'App checkout changed during package preparation.')
        original = {path: path.read_bytes() for path in paths}
        generated = {path: (stage / (PUBLIC_PIN if path == PIN else path).relative_to(ROOT)).read_bytes()
                     for path in paths}
        try:
            for path, data in generated.items():
                path.write_bytes(data)
            run('git', 'commit', '--only', '-m', f'update: synchronize public kits with {revision[:12]}',
                '-m', f'pin both revisions and link the verified {tag} downloads with matching swiftpm checksums.',
                '--', *paths)
        except BaseException:
            if git('rev-parse', 'HEAD') == head:
                for path, data in original.items():
                    if path.read_bytes() == generated[path]:
                        path.write_bytes(data)
            raise
        for path, data in generated.items():
            require(path.read_bytes() == data, f'Generated wrapper changed during commit: {path}')
        check_private(revision)


def validate(revision, head, branch, expected):
    require(git('rev-parse', 'HEAD') == head and git('branch', '--show-current') == branch,
            'App HEAD or branch changed during release.')
    require(revision == pinned_revision() == PUBLIC_PIN.read_text().strip(), 'Release revisions differ.')
    run('git', 'diff', '--exit-code', '--quiet', head, '--', PIN, PUBLIC)
    check_private(revision)
    check_project(ROOT, expected)
    verify_assets(ROOT, revision, expected)
    check_private(revision)
    require(git('rev-parse', 'HEAD') == head and pinned_revision() == revision, 'Release inputs changed.')
    run('git', 'diff', '--exit-code', '--quiet', head, '--', PIN, PUBLIC)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['sync', 'verify'])
    parser.add_argument('head')
    parser.add_argument('branch')
    args = parser.parse_args()
    require(os.getenv('MIMI_RELEASE_LOCAL_KITS') != '1', 'Local kits cannot be published.')
    require((PRIVATE / '.git').exists() and not PRIVATE.is_symlink(), 'Public releases require the private checkout.')
    check_origin(PRIVATE, 'senatov/MiMiKits')
    check_origin(ROOT, REPO)
    expected = modules(PRIVATE)
    require(expected, 'Missing private modules.')
    check_project(ROOT, expected)
    check_wrappers(ROOT, expected, False)
    if args.action == 'verify':
        validate(pinned_revision(), args.head, args.branch, expected)
        return
    require(os.getenv('MIMI_RELEASE_LOCAL_ONLY') != '1', 'Local-only mode cannot publish packages.')
    require(git('rev-parse', 'HEAD') == args.head and git('branch', '--show-current') == args.branch
            and not git('status', '--porcelain'), 'App checkout changed before synchronization.')
    target = remote_head(ROOT, args.branch)
    run('git', 'merge-base', '--is-ancestor', target, args.head)
    revision = sync_private()
    if revision != PUBLIC_PIN.read_text().strip() or revision != pinned_revision():
        update_wrappers(revision, expected, target, args.head)
    else:
        validate(revision, args.head, args.branch, expected)


if __name__ == '__main__':
    try:
        main()
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f'[MiMiKits] Release stopped: {error}')
