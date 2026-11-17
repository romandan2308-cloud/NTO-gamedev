#!/usr/bin/env python3
"""Check an unpacked candidate's provenance and ZIP contents; does not run Windows."""
import argparse
import hashlib
import json
import re
import struct
from pathlib import Path
from zipfile import BadZipFile, ZipFile

DOCUMENTS = {
    'manifest.json', 'player.md', 'protocol.md', 'licenses.md',
    'espeak-tool-copyright.txt', 'Godot-LICENSE.txt', 'Godot-COPYRIGHT.txt',
}


def verify(path: Path) -> dict:
    with ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or any('/' in n or '\\' in n or n in ('.', '..') for n in names):
            raise ValueError('Duplicate entries or paths inside the archive')
        if not DOCUMENTS.issubset(names):
            raise ValueError('Missing manifest, instructions or licenses')
        if archive.testzip() is not None:
            raise ValueError('ZIP CRC mismatch')
        manifest = json.loads(archive.read('manifest.json'))
        commit = manifest.get('source_commit', '')
        if not re.fullmatch(r'[0-9a-f]{40}', commit):
            raise ValueError('Manifest must identify the full source commit')
        platform = 'windows' if 'Shaurma.exe' in names else 'linux' if 'Shaurma.x86_64' in names else ''
        if not platform:
            raise ValueError('Missing standalone executable')
        binary = manifest['executables'][platform]
        expected_name = 'Shaurma.exe' if platform == 'windows' else 'Shaurma.x86_64'
        if binary.get('file') != expected_name or set(names) != DOCUMENTS | {expected_name}:
            raise ValueError('Unexpected files or executable name')
        if archive.getinfo(expected_name).file_size != binary['bytes']:
            raise ValueError('Executable size mismatch')
        digest = hashlib.sha256()
        header = b''
        with archive.open(expected_name) as stream:
            while chunk := stream.read(1024 * 1024):
                if not header:
                    header = chunk[:4096]
                digest.update(chunk)
        if digest.hexdigest() != binary['sha256']:
            raise ValueError('Executable SHA-256 mismatch')
        if platform == 'windows':
            if header[:2] != b'MZ' or len(header) < 64:
                raise ValueError('Not a Windows PE executable')
            pe = struct.unpack_from('<I', header, 60)[0]
            if pe + 26 > len(header) or header[pe:pe + 4] != b'PE\0\0':
                raise ValueError('Invalid PE header')
            if struct.unpack_from('<H', header, pe + 4)[0] != 0x8664 or struct.unpack_from('<H', header, pe + 24)[0] != 0x20B:
                raise ValueError('Expected Windows x86_64 / PE32+')
        elif header[:6] != b'\x7fELF\x02\x01' or struct.unpack_from('<H', header, 18)[0] != 62:
            raise ValueError('Expected Linux x86_64 ELF')
    archive_digest = hashlib.sha256()
    with path.open('rb') as stream:
        while chunk := stream.read(1024 * 1024):
            archive_digest.update(chunk)
    return {
        'archive': path.name, 'bytes': path.stat().st_size,
        'sha256': archive_digest.hexdigest(), 'source_commit': commit,
        'platform': platform, 'integrity': 'passed',
        'runtime': 'not_tested_by_this_tool', 'external_playtest': 'not_tested_by_this_tool',
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(verify(args.archive), ensure_ascii=False, indent=2))
    except (ValueError, KeyError, OSError, struct.error, BadZipFile) as exc:
        parser.exit(1, f'Package verification failed: {exc}\n')
