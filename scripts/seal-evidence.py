#!/usr/bin/env python3
"""Seal a finished native-evidence directory and verify independent backups.
Usage: seal-evidence.py EVIDENCE_DIR BACKUP_ROOT [BACKUP_ROOT ...]
Writes SHA256-MANIFEST.json (refuses to overwrite), copies the directory into each backup root,
re-hashes every backup file against the manifest and writes <name>-backup-verification.json beside the evidence."""
import hashlib, json, os, shutil, sys, datetime

def digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()

def walk(root):
    for base, _, names in os.walk(root):
        for name in sorted(names):
            full = os.path.join(base, name)
            rel = os.path.relpath(full, root)
            if rel != 'SHA256-MANIFEST.json':
                yield rel, full

evidence = os.path.abspath(sys.argv[1]).rstrip('/')
manifest_path = os.path.join(evidence, 'SHA256-MANIFEST.json')
if os.path.exists(manifest_path):
    sys.exit('Evidence already sealed; refusing to overwrite the manifest.')
entries = [{'path': rel, 'bytes': os.path.getsize(full), 'sha256': digest(full)} for rel, full in sorted(walk(evidence))]
manifest = {'evidence': evidence, 'files': len(entries), 'bytes': sum(e['bytes'] for e in entries), 'entries': entries}
with open(manifest_path, 'w') as f:
    json.dump(manifest, f, indent=1)
manifest_sha = digest(manifest_path)
name = os.path.basename(evidence)
receipt = {'verifiedAt': datetime.date.today().isoformat(), 'source': evidence, 'files': len(entries),
           'bytes': manifest['bytes'], 'manifestSha256': manifest_sha, 'backups': []}
for root in sys.argv[2:]:
    target = os.path.join(os.path.abspath(root), name)
    if os.path.exists(target):
        sys.exit(f'Backup target exists, not overwriting: {target}')
    shutil.copytree(evidence, target)
    expected = {e['path']: e for e in entries}
    mismatches, seen = [], set()
    for rel, full in walk(target):
        seen.add(rel)
        e = expected.get(rel)
        if not e or os.path.getsize(full) != e['bytes'] or digest(full) != e['sha256']:
            mismatches.append(rel)
    mismatches += [p for p in expected if p not in seen]
    extra = sorted(seen - set(expected))
    receipt['backups'].append({'path': target, 'manifestSha256': digest(os.path.join(target, 'SHA256-MANIFEST.json')),
                               'mismatches': len(mismatches), 'extraFiles': extra, 'mismatchList': mismatches[:20]})
with open(os.path.join(os.path.dirname(evidence), name + '-backup-verification.json'), 'w') as f:
    json.dump(receipt, f, indent=1)
print(json.dumps({k: v for k, v in receipt.items()}, indent=1))
sys.exit(1 if any(b['mismatches'] or b['extraFiles'] for b in receipt['backups']) else 0)
