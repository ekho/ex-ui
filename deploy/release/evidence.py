"""Collect pinned package sources and notices without exporting user caches."""
import base64
import hashlib
import json
import re
import shutil
import subprocess
import tarfile
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

root = Path.cwd()
lock = root / 'panel/frontend/package-lock.json'
npm = root / 'npm'
proxy = root / 'go'
notice = re.compile(r'^(licen[cs]e|notice|copyright|copying|authors|patents|ofl)([._-].*)?$', re.I)


def packages():
    for path, pkg in json.loads(lock.read_text())['packages'].items():
        if path:
            yield path, pkg


def fetch(pkg):
    url = pkg['resolved']
    if not url.startswith('https://registry.npmjs.org/') or not pkg['integrity'].startswith('sha512-'):
        raise ValueError(f'Unsupported npm source {url}')
    checksum = base64.b64decode(pkg['integrity'][7:], validate=True).hex()
    target = npm / (checksum + '.tgz')
    subprocess.run(['curl', '-fsSL', '--retry', '3', '--proto', '=https', '-o', target, url], check=True)
    if hashlib.sha512(target.read_bytes()).hexdigest() != checksum:
        raise ValueError(f'Incorrect npm integrity for {url}')
    return target


def texts(label, files):
    print('\n====', label, '====')
    found = False
    for name, read in files:
        if notice.fullmatch(Path(name).name):
            print('\n---', name, '---')
            print(read().decode('utf-8', 'replace'))
            found = True
    if found:
        return
    if label.startswith('npm '):
        key = label.rsplit(' ', 1)[0]
        if key not in Path(__file__).with_name('npm-notices.txt').read_text().splitlines():
            raise ValueError(f'missing npm notice for {key}')
        print('See the supplemental npm notices above.')
    else:
        print('REVIEW: no notice file detected')


def collect_npm():
    npm.mkdir()
    host = subprocess.check_output(['node', '-p', 'process.platform'], text=True).strip()
    unique = {p['integrity']: p for _, p in packages()
              if set(p.get('os', ['linux'])) & {'linux', host}
              and set(p.get('cpu', ['x64'])) & {'x64', 'arm64'}}
    with ThreadPoolExecutor(8) as pool:
        for pkg, path in zip(unique.values(), pool.map(fetch, unique.values())):
            with tarfile.open(path) as archive:
                manifest = json.load(archive.extractfile(next(f for f in archive if re.fullmatch(r'[^/]+/package.json', f.name))))
                label = f"npm {manifest['name']}@{manifest['version']} {manifest.get('license', 'REVIEW')}"
                texts(label, ((f.name, lambda: archive.extractfile(f).read()) for f in archive if f.isfile()))


def collect_go():
    sums = {}
    for line in Path('panel/go.sum').read_text().splitlines():
        module, version, checksum = line.split()
        sums[module + '@' + version] = checksum
    deps = json.loads(subprocess.check_output(['go', 'mod', 'edit', '-json'], cwd='panel'))['Require']
    keys = [dep['Path'] + '@' + dep['Version'] for dep in deps]
    needed = {key: sums[key] for key in keys}
    for binary in ('x-ui', 'xray', 'mtg'):
        for line in Path(binary + '.modules').read_text().splitlines():
            fields = line.split()
            if fields and fields[0] == 'dep':
                _, module, version, checksum = fields
                key = module + '@' + version
                if needed.setdefault(key, checksum) != checksum:
                    raise ValueError(f'Inconsistent Go checksum {key}')
    needed['github.com/mhsanaei/mtg-multi@v1.17.0'] = 'h1:2iCPU7xZWqsack0VJTpTtFIpefo5WMQKInSyF6OjDFo='
    data = subprocess.check_output(['go', 'mod', 'download', '-json', *needed], text=True, cwd='panel')
    cache = Path(subprocess.check_output(['go', 'env', 'GOMODCACHE'], text=True).strip()) / 'cache/download'
    while data.strip():
        data = data.lstrip()
        item, end = json.JSONDecoder().raw_decode(data)
        data = data[end:]
        key = item['Path'] + '@' + item['Version']
        if needed.pop(key) != item['Sum']:
            raise ValueError(f'Go module mismatch {key}')
        for field in ('Zip', 'GoMod', 'Info'):
            source = Path(item[field])
            dest = proxy / source.relative_to(cache)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)
        with zipfile.ZipFile(item['Zip']) as archive:
            texts('Go ' + key, ((n, lambda: archive.read(n)) for n in archive.namelist() if not n.endswith('/')))
    if needed:
        raise ValueError(f'Missing Go modules {needed}')


if __name__ == '__main__':
    collect_go()
    collect_npm()
