"""Regression checks using disposable copies of project and wrapper files."""
import shutil
import tempfile
import unittest
from pathlib import Path

from check_release import ROOT, check_project, check_wrappers, modules


class ReleaseGraphTests(unittest.TestCase):
    def setUp(self):
        fixture = tempfile.TemporaryDirectory()
        self.addCleanup(fixture.cleanup)
        self.root = Path(fixture.name)
        self.project = self.root / 'MiMiNavigator.xcodeproj/project.pbxproj'
        self.project.parent.mkdir()
        shutil.copyfile(ROOT / self.project.relative_to(self.root), self.project)
        self.expected = modules(ROOT / 'BinaryPackages')

    def test_project_links(self):
        check_project(self.root, self.expected)
        original = self.project.read_text()
        cases = {
            'source reference': original.replace('relativePath = BinaryPackages/ArchiveKit;', 'relativePath = Packages/ArchiveKit;'),
            'product': original.replace('productName = ArchiveKit;', 'productName = OtherKit;'),
            'link': ''.join(line for line in original.splitlines(True) if '/* ArchiveKit in Frameworks */,' not in line),
        }
        for label, damaged in cases.items():
            with self.subTest(case=label):
                self.project.write_text(damaged)
                with self.assertRaises(SystemExit):
                    check_project(self.root, self.expected)

    def test_public_wrappers(self):
        folder = self.root / 'BinaryPackages'
        shutil.copytree(ROOT / 'BinaryPackages', folder, ignore=shutil.ignore_patterns('.build', '.swiftpm'))
        check_wrappers(self.root, self.expected, False)
        manifest = folder / 'ArchiveKit/Package.swift'
        manifest.write_text(manifest.read_text().replace('checksum: "', 'checksum: "invalid'))
        with self.assertRaisesRegex(SystemExit, 'checksum'):
            check_wrappers(self.root, self.expected, False)
        manifest.unlink()
        with self.assertRaisesRegex(SystemExit, 'mismatch'):
            check_wrappers(self.root, self.expected, False)


if __name__ == '__main__':
    unittest.main()
