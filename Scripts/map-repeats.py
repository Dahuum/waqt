"""Build all same-letter repeat groups from scratch, without app data or networking."""
from bisect import bisect_right
from collections import defaultdict
import csv
import json
import re
import unicodedata
from warsh_source import lines, root, surahs

out = root / 'build' / 'warsh-corpus'
out.mkdir(parents=True, exist_ok=True)
letters = re.compile('[^ء-غف-يٱیے]')
rows = []
original = []
refs = []
for gid, line in enumerate(lines, 1):
    tokens = ''.join(' ' if unicodedata.category(c).startswith('P') else c for c in line).split()
    words = [word for word in tokens if letters.sub('', word)]
    original.append(words)
    rows.append(tuple(letters.sub('', word) for word in words))
    surah = bisect_right(surahs, gid)
    refs.append(f'{surah}:{gid-surahs[surah-1]+1}')

def groups(mode, width):
    table = defaultdict(list)
    for i, row in enumerate(rows):
        if len(row) < width:
            continue
        if mode == 'whole':
            table[row].append((i, 0))
        elif mode == 'opening':
            table[row[:width]].append((i, 0))
        elif mode == 'ending':
            table[row[-width:]].append((i, len(row)-width))
        else:
            for start in range(len(row)-width+1):
                table[row[start:start+width]].append((i, start))
    for key, hits in table.items():
        if hits[0][0] != hits[-1][0]:
            verse, start = hits[0]
            yield dict(mode=mode, words=len(key), sample=' '.join(original[verse][start:start+len(key)]),
                       occurrences=len(hits), ayat=len(set(i for i, _ in hits)),
                       locations=[[refs[i], pos+1] for i, pos in hits])

summary = {}
with (out/'repeats.jsonl').open('w', encoding='utf8') as output:
    for mode in ('whole','opening','ending','anywhere'):
        counts = {}
        for width in range(1, max(map(len, rows))+1):
            found = sorted(groups(mode, width), key=lambda item: -item['ayat'])
            if not found:
                break  # every longer repeated sequence would have a repeated shorter one
            for group in found:
                output.write(json.dumps(group, ensure_ascii=False, separators=(',', ':'))+'\n')
            counts[width] = len(found)
            if mode == 'whole':
                with (out/'whole-ayat.csv').open('w', encoding='utf-8-sig', newline='') as file:
                    csvout = csv.writer(file, lineterminator='\n')
                    csvout.writerow(['First Warsh spelling', 'Ayat', 'Surah:ayah references'])
                    for group in found:
                        csvout.writerow([group['sample'], group['ayat'], ' · '.join(x[0] for x in group['locations'])])
                assert len(found) == 90 and sum(g['ayat'] for g in found) == 252
                break
        summary[mode] = counts
assert max(summary['anywhere']) == 24
assert [summary[k][3] for k in ('opening','ending','anywhere')] == [519,633,5895]
print('Whole-ayah, opening, ending and anywhere groups:', {k:sum(v.values()) for k,v in summary.items()})
