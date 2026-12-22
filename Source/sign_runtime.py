"""Sign each bundled Mach-O with the same Developer ID as Whisprout."""
import concurrent.futures
from pathlib import Path
import re
import subprocess
import sys
import time

root = Path(sys.argv[1]).resolve(strict=True)
identity = sys.argv[2].upper()
if not re.fullmatch('[A-F0-9]{40}', identity):
    raise SystemExit('Expected the fingerprint of a Developer ID Application identity')
identities = subprocess.check_output(['/usr/bin/security', 'find-identity', '-v', '-p', 'codesigning'], text=True)
if f'{identity} "Developer ID Application: ' not in identities:
    raise SystemExit('No valid matching Developer ID Application identity in Keychain')

def is_code(path):
    with path.open('rb') as f:
        return f.read(4).hex() in {
            'cffaedfe', 'cefaedfe', 'feedface', 'feedfacf',
            'cafebabe', 'cafebabf', 'bebafeca', 'bfbafeca',
        }

def sign(path):
    name = str(path.relative_to(root))
    identifier = 'app.whisprout.mac.runtime.' + re.sub('[^a-zA-Z0-9.-]', '-', name)
    args = ['/usr/bin/codesign', '--force', '--sign', identity, '--timestamp',
            '--options', 'runtime', '--identifier', identifier, str(path)]
    for attempt in range(3):
        result = subprocess.run(args, capture_output=True, text=True)
        if not result.returncode:
            break
        if 'timestamp' not in result.stderr.lower() or attempt == 2:
            raise SystemExit(f'{name}: {result.stderr}')
        time.sleep(2 ** attempt)
    subprocess.run(['/usr/bin/codesign', '--verify', '--strict', str(path)], check=True)

for link in root.rglob('*'):
    if link.is_symlink() and root not in link.resolve().parents:
        raise SystemExit('Runtime contains an external link')
python = root / 'python/bin/python3.12'
files = [p for p in sorted(root.rglob('*')) if not p.is_symlink() and p.is_file() and is_code(p)]
if python not in files or not any(p.suffix == '.so' for p in files):
    raise SystemExit('Incomplete runtime')
# Let Keychain handle the first access prompt before starting other signers.
sign(python)
files.remove(python)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    for n, _ in enumerate(pool.map(sign, files), 1):
        if n % 40 == 0:
            print(f'Verified {n} of {len(files)} libraries', flush=True)
print(f'Signed and verified Python and {len(files)} libraries')
