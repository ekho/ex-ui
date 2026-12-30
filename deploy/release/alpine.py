"""Collect exact Alpine recipes, local patches and source archives without executing APKBUILD."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
from pathlib import Path
import re
import subprocess
import sys


def inputs(installed, lock):
    packages = set()
    for block in installed.read_text().strip().split('\n\n'):
        fields = dict(line.split(':', 1) for line in block.splitlines() if line.startswith(('o:', 'c:')))
        packages.add((fields['o'], fields['c']))
    files = {}
    recipes = set()
    for line in lock.read_text().splitlines():
        if match := re.fullmatch(r'\[([a-z0-9+.-]+) ([0-9a-f]{40})\]', line):
            package, revision = match.groups()
            if package in ('.', '..'):
                raise ValueError(f'Alpine recipe mismatch for {package}')
            recipes.add((package, revision))
            continue
        checksum, origin, name = line.split()
        if name != Path(name).name or name in ('.', '..') or not re.fullmatch('[a-f0-9]{128}', checksum):
            raise ValueError('invalid Alpine input')
        url = {'git': f'https://raw.githubusercontent.com/alpinelinux/aports/{revision}/main/',
               'dist': 'https://distfiles.alpinelinux.org/distfiles/v3.25/'}[origin]
        dest = Path('alpine') / f'{package}-{revision}' / name
        if dest in files:
            raise ValueError(f'duplicate Alpine input {dest}')
        files[dest] = (url + (f'{package}/' if origin == 'git' else '') + name, checksum)
    if not packages <= recipes or {p for p, _ in packages} != {p for p, _ in recipes}:
        raise ValueError('Alpine recipe mismatch')
    if any(Path('alpine') / f'{pkg}-{rev}' / 'APKBUILD' not in files for pkg, rev in recipes):
        raise ValueError('incomplete Alpine recipes')
    return files


def verify(path, checksum):
    with path.open('rb') as stream:
        if hashlib.file_digest(stream, 'sha512').hexdigest() != checksum:
            raise ValueError(f'Alpine checksum mismatch for {path}')


def fetch(item):
    path, (url, checksum) = item
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['curl', '-fsSL', '--retry', '3', '--proto', '=https', url, '-o', path], check=True)
    verify(path, checksum)


if __name__ == '__main__':
    files = inputs(Path(sys.argv[1]), Path(__file__).with_name('alpine.lock'))
    if sys.argv[2:] == ['--check-only']:
        sys.exit(0)
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(fetch, files.items()))
