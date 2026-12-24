"""Check the published tables, exercise queries and reject corrupt but parseable copies."""
import csv
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import sqlite3
import sys
import subprocess
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root/'Scripts'))
from verify_letters import validate
from letter_index import split_at, kind

folder = root/'build/letters'
with ZipFile(folder/'warsh-letters.zip') as archive:
    manifest = json.loads(archive.read('manifest.json'))
    for name, digest in manifest['files'].items():
        assert sha256(archive.read(name)).hexdigest() == digest, name
        assert sha256((folder/name).read_bytes()).hexdigest() == digest, name

def read(name):
    with (folder/(name+'.csv')).open(encoding='utf-8-sig', newline='') as f:
        yield from csv.DictReader(f)

expected = Counter({r['glyph']:int(r['occurrences']) for r in read('letters')})
assert sum(expected.values()) == 325147 and len(expected) == 35
for scope,n in [('surah',114),('gid',6214),('page',638),('thumn',480),('hizb',60),('juz',30)]:
    observed = Counter()
    covered = set()
    for r in read('by-'+scope):
        covered.add(int(r[scope]))
        observed[r['glyph']] += int(r['occurrences'])
    assert observed == expected and len(covered)==n, scope
for name,count in [('word-forms',77431),('vocabulary',77431),('letter-units',325147)]:
    assert sum(int(r['occurrences']) for r in read(name)) == count, name

original = sqlite3.connect((folder/'warsh.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
memory = sqlite3.connect(':memory:')
original.backup(memory)
original.close()
memory.executescript((root/'Scripts/letter-queries.sql').read_text())
def reject(change):
    memory.execute('savepoint fixture')
    try:
        memory.execute(change)
        assert memory.execute('SELECT changes()').fetchone()[0] > 0, change
        try:
            validate(memory)
        except ValueError:
            return
        raise AssertionError('Corrupt index accepted: '+change)
    finally:
        memory.execute('rollback to fixture')
        memory.execute('release fixture')

for change in [
    "UPDATE scalars SET byte_start=10 WHERE pos=1",
    "UPDATE scalars SET letter_id=2 WHERE pos=1",
    "UPDATE letters SET unit='ب' WHERE letter_id=1",
    "UPDATE words SET spelling='ا' WHERE word_id=1",
    "UPDATE words SET thumn=9 WHERE gid=91 AND thumn=10",
    "UPDATE verses SET page=4 WHERE gid=1",
    "UPDATE inventory SET frequency=0 WHERE cp=95",
]:
    reject(change)
memory.close()
for operation in [lambda: split_at(91,'no sign'),lambda: split_at(91,'x۞y۞'),lambda: kind('X')]:
    try:
        operation()
    except ValueError:
        continue
    raise AssertionError('Invalid source accepted')
for args,n in [
    (['--word','الله'],2153),
    (['--letter','م','--surah','1'],15),
    (['--letter','ل','--position','initial','--with-mark','U+0651'],950),
    (['--character','U+0651'],21724),
    (['--verse','2:139'],120)
]:
    result = subprocess.run([sys.executable, str(root/'Scripts/warsh-query.py'),
                             '--db',str(folder/'warsh.sqlite'),'--limit','1',*args],
                            check=True,text=True,capture_output=True)
    assert result.stderr.startswith(f'Occurrences: {n} |') and len(result.stdout.splitlines()) == 2
print('Verified all archive checksums, summary totals and queries. Rejected 10 damaged fixtures.')
