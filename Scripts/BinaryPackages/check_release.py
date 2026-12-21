"""Check the package graph that will actually be linked into the release."""
import json
import os
import re
import subprocess
import sys

from configure import build_inputs
from source import ROOT, pinned_revision


def require(condition, message):
    if not condition:
        raise SystemExit(f'[MiMiKits] {message}')


def modules(folder):
    return {p.parent.name for p in folder.glob('*/Package.swift')}


def check_project(root, expected):
    project = root / 'MiMiNavigator.xcodeproj/project.pbxproj'
    data = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', project]))
    objects = data['objects']
    refs = objects[data['rootObject']]['packageReferences']
    packages = {}
    for key in refs:
        path = objects[key].get('relativePath', '')
        require(not path.startswith('Packages/'), f'Private source reference in release project: {path}')
        if path.startswith('BinaryPackages/'):
            name = path.split('/', 1)[1]
            require(name not in packages, f'Duplicate package reference: {name}')
            packages[name] = key
    require(set(packages) == expected, f'Xcode package mismatch: {sorted(set(packages) ^ expected)}')
    target = next(item for item in objects.values()
                  if item['isa'] == 'PBXNativeTarget' and item['name'] == 'MiMiNavigator')
    linked = [objects[file].get('productRef') for phase in target['buildPhases']
              if objects[phase]['isa'] == 'PBXFrameworksBuildPhase' for file in objects[phase]['files']]
    for name, key in packages.items():
        products = [ref for ref in target['packageProductDependencies']
                    if objects[ref].get('productName') == name and objects[ref].get('package') == key]
        require(len(products) == 1 and linked.count(products[0]) == 1,
                f'Check package product and Frameworks link for {name} in {project}')


def check_wrappers(root, expected, local):
    folder = root / 'BinaryPackages'
    require(modules(folder) == expected, f'Wrapper mismatch: {sorted(modules(folder) ^ expected)}')
    tags = set()
    checksums = {}
    for kit in sorted(expected):
        package = folder / kit
        manifest = (package / 'Package.swift').read_text()
        require(f'.library(name: "{kit}", targets: ["{kit}Dependencies"])' in manifest
                and f'.target(name: "{kit}Dependencies", dependencies: ["{kit}"' in manifest,
                f'Broken product or target in {kit}/Package.swift')
        require((package / 'Sources' / f'{kit}Dependencies' / 'Dependencies.swift').is_file(),
                f'Missing dependency target for {kit}')
        if local:
            require(f'.binaryTarget(name: "{kit}", path: "{kit}.xcframework")' in manifest
                    and (package / f'{kit}.xcframework/Info.plist').is_file(), f'Invalid local wrapper for {kit}')
        else:
            match = re.search(rf'\.binaryTarget\(name: "{kit}", url: "https://github.com/senatov/'
                              rf'MiMiNavigator/releases/download/(kits-[0-9a-f]{{16}})/{kit}\.xcframework.zip", '
                              r'checksum: "([0-9a-f]{64})"\)', manifest)
            require(match, f'Invalid public target or checksum for {kit}')
            tags.add(match[1])
            checksums[kit + ".xcframework.zip"] = match[2]
    require(len(tags) <= 1, 'Public wrappers reference different artifact sets.')
    return next(iter(tags), None), checksums


def main():
    revision = pinned_revision()
    checkout = ROOT / 'Packages'
    public = (ROOT / 'BinaryPackages/MiMiKits.revision').read_text().strip()
    require(re.fullmatch('[0-9a-f]{40}', public), 'Invalid public revision.')
    expected = modules(checkout if checkout.exists() else ROOT / 'BinaryPackages')
    require(expected, 'Missing package manifests.')
    if checkout.exists():
        refs = subprocess.check_output(['git', '-C', checkout, 'branch', '-r', '--contains', revision], text=True)
        if not refs.strip():
            print('[MiMiKits] No local remote-tracking branch contains this revision. '
                  'Check git -C Packages status -sb before distributing the app.', file=sys.stderr)
    check_project(ROOT, expected)
    check_wrappers(ROOT, expected, False)
    local = public != revision or os.getenv('MIMI_RELEASE_LOCAL_KITS') == '1'
    if local:
        print(f'[MiMiKits] Public wrappers {public[:12]}, using isolated binaries {revision[:12]}.', flush=True)
        try:
            graph, _ = build_inputs()
        except (SystemExit, OSError, ValueError, KeyError) as error:
            print(f'[MiMiKits] {error}\nRebuilding the pinned archives now.', flush=True)
            subprocess.run(['zsh', 'Scripts/rebuild_private_kits.zsh'], cwd=ROOT, check=True)
            graph, _ = build_inputs()
        require(set(graph) == expected, f'Binary graph mismatch: {sorted(set(graph) ^ expected)}')
        if '--prepared' in sys.argv:
            release = ROOT / 'build/binary-packages/release'
            require((release / 'BinaryPackages/MiMiKits.revision').read_text().strip() == revision,
                    'Isolated release revision differs from the private pin.')
            check_project(release, expected)
            check_wrappers(release, expected, True)
    print(f'[MiMiKits] {len(expected)} packages checked at {revision}.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, KeyError, ValueError, StopIteration, subprocess.CalledProcessError) as error:
        sys.exit(f'[MiMiKits] Check package manifests and Xcode references: {error}')
