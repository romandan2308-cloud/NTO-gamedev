import importlib.util
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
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


if __name__ == '__main__':
    unittest.main()
