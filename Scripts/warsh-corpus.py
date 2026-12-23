"""Export canonical verse records for local retrieval experiments. No user data."""
from bisect import bisect_right
import json
from hashlib import sha256
from warsh_source import root, digest, lines, starts, surahs, names, splits, array

edition = 'ma-muhammadi-warsh-v1.0.0'
pages = array("pageStarts")
arabic = array("arabic")
assert len(surahs) == len(names) == len(arabic) == 114
assert len(lines) == 6214 and len(starts) == 481 and len(pages) == 639
assert starts[-1] == pages[-1] == 6215
assert all(a == sorted(set(a)) and a[0] == 1 for a in [surahs, starts, pages])
assert len(splits) == 12

def record(gid, text):
    surah = bisect_right(surahs, gid)
    ayah = gid - surahs[surah - 1] + 1
    assert text.endswith(f'﴿{ayah}﴾')
    thumn = bisect_right(starts, gid)
    split = thumn in splits and starts[thumn - 1] == gid
    parts = [thumn - 1, thumn] if split else [thumn]
    if split:
        assert '۞' in text
    return dict(id=f'{edition}:{surah}:{ayah}', gid=gid, surah=surah, ayah=ayah,
                surah_name=names[surah - 1], surah_ar=arabic[surah - 1],
                page_mushafma=bisect_right(pages, gid) + 2, text=text,
                locations=[dict(thumn=n, hizb=(n-1)//8+1, juz=(n-1)//16+1) for n in parts],
                previous=gid-1 if ayah > 1 else None,
                following=gid+1 if gid < len(lines) and gid+1 not in surahs else None)

records = [record(i, text) for i, text in enumerate(lines, 1)]
assert len({r['id'] for r in records}) == 6214
assert sum(len(r['locations']) == 2 for r in records) == 12
for key, count in [('thumn', 480), ('hizb', 60), ('juz', 30)]:
    assert {loc[key] for r in records for loc in r['locations']} == set(range(1, count+1))
assert {r['page_mushafma'] for r in records} == set(range(3, 641))
out = root / 'build' / 'warsh-corpus'
out.mkdir(parents=True, exist_ok=True)
data = ''.join(json.dumps(r, ensure_ascii=False, separators=(',', ':')) + '\n' for r in records).encode()
assert [json.loads(line)['text'] for line in data.splitlines()] == lines
manifest = dict(edition=edition, rows=len(records), source_sha256=digest,
                jsonl_sha256=sha256(data).hexdigest(),
                attribution='© 2026 Noureddine El-Ahmadi. Adapted metadata, original verse text.',
                license='https://creativecommons.org/licenses/by/4.0/',
                source='https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5')
(out / 'verses.jsonl').write_bytes(data)
(out / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n')
print(f"Verified {len(records)} canonical Warsh records in {out}")
