import importlib.util
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import subprocess
import sys
from zipfile import ZipFile

spec = importlib.util.spec_from_file_location('verify_package', Path(__file__).parents[2] / 'tools/verify_package.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class PackageVerificationTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / 'candidate.zip'

    def make(self, platform='windows', bad_hash=False, extra=None, omit=None):
        binary = bytearray(256)
        name = 'Shaurma.exe' if platform == 'windows' else 'Shaurma.x86_64'
        if platform == 'windows':
            binary[:2] = b'MZ'
            struct.pack_into('<I', binary, 60, 128)
            binary[128:132] = b'PE\0\0'
            struct.pack_into('<H', binary, 132, 0x8664)
            struct.pack_into('<H', binary, 152, 0x20B)
        else:
            binary[:6] = b'\x7fELF\x02\x01'
            struct.pack_into('<H', binary, 18, 62)
        manifest = {'source_commit': 'a' * 40, 'executables': {platform: {
            'file': name, 'bytes': len(binary),
            'sha256': '0' * 64 if bad_hash else hashlib.sha256(binary).hexdigest(),
        }}}
        with ZipFile(self.path, 'w') as z:
            for filename in module.DOCUMENTS - {'manifest.json', omit}:
                z.writestr(filename, 'fixture')
            z.writestr('manifest.json', json.dumps(manifest))
            z.writestr(name, binary)
            if extra:
                z.writestr(extra, 'unexpected')

    def test_windows_integrity_is_not_runtime_evidence(self):
        self.make()
        result = module.verify(self.path)
        self.assertEqual(result['integrity'], 'passed')
        self.assertEqual(result['runtime'], 'not_tested_by_this_tool')

    def test_linux(self):
        self.make(platform='linux')
        self.assertEqual(module.verify(self.path)['platform'], 'linux')

    def test_modified_executable_is_rejected(self):
        self.make(bad_hash=True)
        with self.assertRaisesRegex(ValueError, 'SHA-256'):
            module.verify(self.path)

    def test_missing_license_is_rejected(self):
        self.make(omit='Godot-LICENSE.txt')
        with self.assertRaisesRegex(ValueError, 'Missing'):
            module.verify(self.path)

    def test_path_and_unexpected_file_are_rejected(self):
        for extra in ('../outside.txt', 'extra.exe'):
            with self.subTest(extra=extra):
                self.make(extra=extra)
                with self.assertRaises(ValueError):
                    module.verify(self.path)

    def test_packaging_modes_write_archives_in_output(self):
        tool = Path(__file__).parents[2] / 'tools/package_playtest.py'
        for mode, suffix in [('playtest', 'T40'), ('candidate', 'T42')]:
            with self.subTest(mode=mode):
                output = Path(self.temp.name) / mode
                for platform, binary in [('windows', 'Shaurma.exe'), ('linux', 'Shaurma.x86_64')]:
                    (output / platform).mkdir(parents=True)
                    (output / platform / binary).write_bytes(b'package-fixture')
                subprocess.run([sys.executable, str(tool), str(output), 'b' * 40, mode], cwd=self.temp.name, check=True, capture_output=True)
                for platform in ['windows', 'linux']:
                    self.assertTrue((output / f'Shaurma-{platform}-{suffix}.zip').exists())
                result = json.loads((output / 'manifest.json').read_text())
                self.assertTrue(result['stage'].startswith(suffix))
                self.assertEqual(result['windows_runtime_test'], 'not_run')


if __name__ == '__main__':
    unittest.main()
