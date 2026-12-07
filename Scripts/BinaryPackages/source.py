"""Resolve and identify the inputs of a private binary build."""
import hashlib
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
PIN = pathlib.Path(__file__).with_name('MiMiKits.revision')
REMOTE = 'https://github.com/senatov/MiMiKits.git'


def pinned_revision():
    revision = PIN.read_text().strip()
    if not re.fullmatch(r'[0-9a-f]{40}', revision):
        raise SystemExit(f'{PIN.name} must contain a full Git commit hash.')
    return revision


def source_repository(revision):
    checkout = ROOT / 'Packages'
    if (checkout / '.git').exists() and has_commit(checkout, revision):
        return checkout

    cache = ROOT / 'build' / 'binary-packages' / 'source.git'
    if not (cache / 'HEAD').exists():
        subprocess.run(['git', 'init', '--bare', str(cache)], check=True)
    if not has_commit(cache, revision):
        subprocess.run(
            ['git', '-C', str(cache), 'fetch', '--no-tags', REMOTE, revision],
            check=True,
        )
    return cache


def has_commit(repository, revision):
    return subprocess.run(
        ['git', '-C', str(repository), 'cat-file', '-e', f'{revision}^{{commit}}'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    ).returncode == 0



def archive_set_id(artifacts, modules):
    digest = hashlib.sha256()
    for module in sorted(modules):
        archive = artifacts / f'{module}.xcframework.zip'
        digest.update(archive.name.encode())
        digest.update(archive.read_bytes())
    return digest.hexdigest()[:16]
