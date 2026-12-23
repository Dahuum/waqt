"""Generate the offline page index from the pinned quran_muhammadi.json in README.md."""
from pathlib import Path
import json
import sys

root = Path(__file__).resolve().parents[1]
rows = json.loads(Path(sys.argv[1]).read_text())
lines = (root / 'Resources/Warsh.txt').read_text().splitlines()
assert len(rows) == len(lines) == 6214
starts = []
for gid, (row, text) in enumerate(zip(rows, lines), 1):
    assert row['gid'] == gid and row['text'] == text
    page = row['page_mushafma']
    if page == 3 + len(starts):
        starts.append(gid)
    assert page == 2 + len(starts) and starts
assert len(starts) == 638
starts.append(6215)
values = ''.join('        ' + ', '.join(map(str, starts[i:i+12])) + ',\n' for i in range(0,len(starts),12))
path = root / 'App/MushafIndex.swift'
head, tail = path.read_text().split('    static let pageStarts = [\n')
path.write_text(head + '    static let pageStarts = [\n' + values + '    ]' + tail.split('    ]',1)[1])
