"""Audit APK files without installing them. Requires Android SDK build-tools."""
import argparse
import csv
import hashlib
import re
import subprocess
import sys
import zipfile
from pathlib import Path


def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def run_tool(path, *args):
    result = subprocess.run([str(path), *map(str, args)], capture_output=True,
                            text=True, encoding='utf-8', errors='replace', check=False)
    return result.returncode, result.stdout + result.stderr


def audit(path, tools):
    suffix = '.bat' if sys.platform == 'win32' else ''
    exe = '.exe' if sys.platform == 'win32' else ''
    with zipfile.ZipFile(path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            raise ValueError(f'Entrada ZIP corrompida: {corrupt}')
    aapt_code, badging = run_tool(tools / ('aapt' + exe), 'dump', 'badging', path)
    sig_code, signature = run_tool(tools / ('apksigner' + suffix), 'verify', '--print-certs', path)
    align_code, _ = run_tool(tools / ('zipalign' + exe), '-c', '-P', '16', '4', path)
    package = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging)
    cert = re.search(r'certificate SHA-256 digest: ([a-fA-F0-9]+)', signature)
    abi = re.search(r'^native-code: (.+)$', badging, re.M)
    return dict(file=path.name, sha256=sha256(path), package=package[1] if package else '',
                version=package[3] if package else '', code=package[2] if package else '',
                certificate=cert[1] if cert else '', abi=abi[1] if abi else '',
                aapt=aapt_code, signature=sig_code, alignment=align_code)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    parser.add_argument('--build-tools', type=Path, required=True)
    parser.add_argument('--report', type=Path, required=True)
    args = parser.parse_args()
    paths = sorted(args.directory.glob('*.apk'))
    if not paths:
        parser.error('Nenhum APK encontrado.')
    rows = [audit(path, args.build_tools) for path in paths]
    with args.report.open('w', newline='', encoding='utf-8') as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    failures = [r['file'] for r in rows if any(r[k] for k in ('aapt', 'signature', 'alignment'))
                or not r['package'] or not r['certificate']]
    print(f'{len(rows)} APKs verificados, {len(failures)} falhas.')
    for name in failures:
        print(name)
    return bool(failures)


if __name__ == '__main__':
    sys.exit(main())
