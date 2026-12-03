#!/usr/bin/env python3
"""Package web-editor/dist into a reproducible release archive.

Usage: package-web-editor.py TAG OUTPUT_DIR
TAG is web-editor-vX.Y.Z and must equal the version in web-editor/package.json.
Writes 4wp-editor-X.Y.Z.zip (sorted entries, fixed timestamps, so the same dist gives the same bytes)
and SHA256SUMS. Run `npm ci && npm run build` first."""
import hashlib, json, os, re, sys, zipfile

root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'web-editor'))
tag, out = sys.argv[1], os.path.abspath(sys.argv[2])
match = re.fullmatch(r'web-editor-v(\d+\.\d+\.\d+)', tag)
if not match:
    sys.exit(f'Tag must look like web-editor-vX.Y.Z, got {tag!r}')
version = match.group(1)
declared = json.load(open(os.path.join(root, 'package.json')))['version']
if declared != version:
    sys.exit(f'Tag version {version} does not match web-editor/package.json version {declared}')
dist = os.path.join(root, 'dist')
required = ['index.html', 'THIRD_PARTY_NOTICES.txt']
for name in required:
    if not os.path.isfile(os.path.join(dist, name)):
        sys.exit(f'dist/{name} is missing; run the build first')
files = sorted(os.path.relpath(os.path.join(b, n), dist) for b, _, ns in os.walk(dist) for n in ns)
os.makedirs(out, exist_ok=True)
archive = os.path.join(out, f'4wp-editor-{version}.zip')
prefix = f'4wp-editor-{version}/'
with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for rel in files:
        info = zipfile.ZipInfo(prefix + rel.replace(os.sep, '/'), (2020, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        z.writestr(info, open(os.path.join(dist, rel), 'rb').read())
digest = hashlib.sha256(open(archive, 'rb').read()).hexdigest()
open(os.path.join(out, 'SHA256SUMS'), 'w').write(f'{digest}  {os.path.basename(archive)}\n')
print(f'{os.path.basename(archive)} {digest} ({len(files)} files)')
