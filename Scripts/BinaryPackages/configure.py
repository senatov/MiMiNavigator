#!/usr/bin/env python3
"""Generate public SPM wrappers or a source-free local verification checkout."""
import argparse
import hashlib
import json
import re
import shutil
import subprocess

from source import ROOT, archive_set_id, pinned_revision
OUT = ROOT / 'build' / 'binary-packages'
EXTERNAL = {
    'SwiftyBeaver': ('https://github.com/SwiftyBeaver/SwiftyBeaver', '2.1.1', 'SwiftyBeaver'),
    'GRDB': ('https://github.com/groue/GRDB.swift.git', '7.11.1', 'GRDB.swift'),
}


def build_inputs():
    graph = json.loads((OUT / 'dependencies.json').read_text())
    metadata = json.loads((OUT / 'artifacts' / 'build-info.json').read_text())
    if metadata['sourceRevision'] != pinned_revision():
        raise SystemExit('The private artifacts were built from a different MiMiKits commit. Run Scripts/rebuild_private_kits.zsh first.')
    if sorted(graph) != sorted(metadata['modules']):
        raise SystemExit('The private artifact set is incomplete. Run Scripts/rebuild_private_kits.zsh first.')
    try:
        release_id = archive_set_id(OUT / 'artifacts', graph)
    except FileNotFoundError:
        raise SystemExit('A private archive is missing. Run Scripts/rebuild_private_kits.zsh first.') from None
    if release_id != metadata['releaseID']:
        raise SystemExit('The private archives do not match their build metadata. Run Scripts/rebuild_private_kits.zsh first.')
    return graph, 'kits-' + release_id


def configure(destination, local, graph, tag):
    for kit, dependencies in graph.items():
        folder = destination / 'BinaryPackages' / kit
        folder.mkdir(parents=True, exist_ok=True)
        packages = []
        products = [f'"{kit}"']
        for dependency in dependencies:
            if dependency in graph:
                packages.append(f'.package(path: "../{dependency}")')
                package_name = dependency
            else:
                url, version, package_name = EXTERNAL[dependency]
                packages.append(f'.package(url: "{url}", exact: "{version}")')
            products.append(f'.product(name: "{dependency}", package: "{package_name}")')
        if local:
            subprocess.run(['ditto', '-x', '-k', str(OUT / 'artifacts' / f'{kit}.xcframework.zip'), str(folder)], check=True)
            binary = f'.binaryTarget(name: "{kit}", path: "{kit}.xcframework")'
        else:
            checksum = hashlib.sha256((OUT / 'artifacts' / f'{kit}.xcframework.zip').read_bytes()).hexdigest()
            url = f'https://github.com/senatov/MiMiNavigator/releases/download/{tag}/{kit}.xcframework.zip'
            binary = f'.binaryTarget(name: "{kit}", url: "{url}", checksum: "{checksum}")'
        manifest = '''// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "%s",
    platforms: [.macOS(.v27)],
    products: [.library(name: "%s", targets: ["%sDependencies"])],
    dependencies: [%s],
    targets: [
        %s,
        .target(name: "%sDependencies", dependencies: [%s])
    ]
)
''' % (kit, kit, kit, ', '.join(packages), binary, kit, ', '.join(products))
        (folder / 'Package.swift').write_text(manifest)
        shutil.copy2(ROOT / 'BinaryPackages' / 'LICENSE.md', folder / 'LICENSE.md')
        sources = folder / 'Sources' / f'{kit}Dependencies'
        sources.mkdir(parents=True, exist_ok=True)
        (sources / 'Dependencies.swift').write_text('// This target connects the binary module to its link dependencies.\n')
    (destination / 'BinaryPackages' / 'MiMiKits.revision').write_text(pinned_revision() + '\n')
    project = destination / 'MiMiNavigator.xcodeproj' / 'project.pbxproj'
    text = project.read_text()
    text = re.sub(r'(?<!Binary)Packages/(' + '|'.join(graph) + r')\b', r'BinaryPackages/\1', text)
    project.write_text(text)


def verification_checkout(name='verification'):
    destination = OUT / name
    if destination.exists():
        shutil.rmtree(destination)
    destination.mkdir()
    tracked = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT).decode().split('\0')
    for name in tracked:
        source = ROOT / name
        if not name or name == '.gitmodules' or name.startswith(('Packages/', 'BinaryPackages/')) or not source.is_file():
            continue
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    if (destination / 'Packages').exists():
        raise RuntimeError('Private Packages must not exist in the verification checkout')
    return destination


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', action='store_true', help='Stage public manifests without switching the working project')
    parser.add_argument('--verify', action='store_true', help='Create a source-free checkout with local artifacts')
    parser.add_argument('--release', action='store_true', help='Prepare an isolated release with pinned archives')
    args = parser.parse_args()
    if sum((args.stage, args.verify, args.release)) > 1:
        parser.error('--stage, --release and --verify are mutually exclusive')
    if not (args.stage or args.verify or args.release):
        parser.error('refusing to modify the working project in place; '
                     'pass --stage, --verify or --release')
    if args.release and not (OUT / 'artifacts' / 'build-info.json').exists():
        parser.error('Pinned archives missing. Run zsh Scripts/rebuild_private_kits.zsh first.')
    graph, tag = build_inputs()
    if args.verify:
        destination = verification_checkout()
    elif args.release:
        destination = verification_checkout('release')
    else:  # --stage: public manifests in the build directory, never the working tree
        destination = OUT / 'public-staging'
        project = destination / 'MiMiNavigator.xcodeproj'
        project.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / 'MiMiNavigator.xcodeproj' / 'project.pbxproj', project / 'project.pbxproj')
    configure(destination, args.verify or args.release, graph, tag)
    print(f'Configured {destination}; release tag: {tag}')
