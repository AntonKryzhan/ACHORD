#!/usr/bin/env python3
"""Package the verified single-module VST3 bundle without old binaries or runtime DLLs."""
import argparse
import hashlib
from pathlib import Path
import struct
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = (ROOT / 'VERSION').read_text(encoding='ascii').strip()
MEMBER = 'ACHORD.vst3/Contents/x86_64-win/ACHORD.vst3'


def verify_pe(path, dll):
    with path.open('rb') as f:
        if f.read(2) != b'MZ':
            raise ValueError(f'not a PE file: {path}')
        f.seek(0x3c)
        pe = struct.unpack('<I', f.read(4))[0]
        f.seek(pe)
        if f.read(4) != b'PE\0\0':
            raise ValueError(f'invalid PE header: {path}')
        machine, _, _, _, _, _, flags = struct.unpack('<HHIIIHH', f.read(20))
        if dll and (machine != 0x8664 or not flags & 0x2000):
            raise ValueError(f'not a Windows x64 DLL: {path}')
        if not dll and (flags & 0x2000 or machine not in (0x14c, 0x8664)):
            raise ValueError(f'not a Windows x86/x64 executable: {path}')


def archive(bundle, variant, output):
    module = bundle / 'Contents' / 'x86_64-win' / 'ACHORD.vst3'
    if bundle.name != 'ACHORD.vst3' or not module.is_file():
        raise ValueError(f'expected standard ACHORD.vst3 bundle: {bundle}')
    files = [p for p in bundle.rglob('*') if p.is_file()]
    if files != [module]:
        raise ValueError(f'expected exactly one native module, got {files}')
    verify_pe(module, True)
    suffix = '-avx2' if variant == 'avx2' else ''
    destination = output / f'ACHORD-v{VERSION}-windows-x86_64{suffix}.zip'
    with zipfile.ZipFile(destination, 'x', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        z.write(module, MEMBER)
    with zipfile.ZipFile(destination) as z:
        if z.testzip() is not None or z.namelist() != [MEMBER] or z.read(MEMBER) != module.read_bytes():
            raise RuntimeError(f'ZIP verification failed: {destination}')
    return destination


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--universal', type=Path, required=True)
    ap.add_argument('--avx2', type=Path, required=True)
    ap.add_argument('--installer', type=Path, required=True)
    ap.add_argument('--output', type=Path, required=True)
    args = ap.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    if args.installer.resolve().parent != args.output.resolve():
        raise ValueError('installer must already reside in release output')
    if args.installer.name != f'ACHORD-v{VERSION}-windows-x86_64-Setup.exe':
        raise ValueError('unexpected installer filename')
    verify_pe(args.installer, False)
    files = [archive(args.universal, 'universal', args.output), archive(args.avx2, 'avx2', args.output), args.installer]
    checksums = args.output / f'SHA256SUMS-v{VERSION}.txt'
    with checksums.open('x', encoding='ascii', newline='\n') as f:
        for path in files:
            f.write(f'{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n')
    for path in [*files, checksums]:
        print(f'READY {path}')


if __name__ == '__main__':
    main()
