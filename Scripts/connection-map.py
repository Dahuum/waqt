"""Generate the complete symmetric surah comparison table and offline viewer."""
from collections import Counter
import csv
from itertools import combinations
import json
from zipfile import ZipFile, ZIP_DEFLATED, ZipInfo
from warsh_source import names, root, array, lines

out = root/'build/warsh-corpus'
counts = Counter()
groups = []
verses = {}
for gid,line in enumerate((out/'verses.jsonl').read_text().splitlines(),1):
    row = json.loads(line)
    ref = f"{row['surah']}:{row['ayah']}"
    assert row['gid']==gid and row['text']==lines[gid-1] and ref not in verses
    verses[ref] = [row['text'],row['page_mushafma']]
assert len(verses)==6214
modes = ['whole','opening','ending','anywhere']
widths = [0]*4
for line in (out/'repeats.jsonl').read_text().splitlines():
    row = json.loads(line)
    refs = list(dict.fromkeys(ref for ref,_ in row['locations']))
    assert all(ref in verses for ref in refs) and len(refs)==row['ayat']
    chapters = sorted({int(ref.split(':')[0]) for ref in refs})
    mode = modes.index(row['mode'])
    width = 0 if mode==0 else row['words']
    widths[mode] = max(widths[mode],width)
    if len(chapters)<2:
        continue
    locations = {}
    for ref,start in row['locations']:
        locations.setdefault(ref,[]).append(start-1)
    groups.append([mode,width,row['sample'],refs,list(locations.values()),row['words']])
    for a,b in combinations(chapters,2):
        counts[a,b,mode,width] += 1
assert counts[53,55,1,2] >= 1
assert widths == [0,18,18,24]
assert sum(m==3 and w==3 for a,b,m,w in counts)==2467
assert sum(m==0 for a,b,m,w in counts)==63
csvpath = out/'surah-links.csv'
with csvpath.open('w',encoding='utf-8-sig',newline='') as f:
    writer = csv.writer(f,lineterminator='\n')
    writer.writerow(['From','To','Position','Words (blank for whole)','Distinct shared sequences'])
    for (a,b,m,w),count in sorted(counts.items()):
        writer.writerow([a,b,modes[m],w or '',count])

data = json.dumps(dict(names=names,arabic=array('arabic'),groups=groups,verses=verses,widths=widths),
                  ensure_ascii=False,separators=(',',':')).replace('<','\\u003c')
template = root/'Scripts/surah-map.html'
assert template.is_file()
page = template.read_text().replace('/*WARSH_DATA*/',data)
(out/'surah-map.html').write_text(page)
with ZipFile(out/'surah-map.zip','w') as bundle:
    for path in [out/'surah-map.html',csvpath,out/'manifest.json',out/'verses.jsonl']:
        bundle.writestr(ZipInfo(path.name),path.read_bytes(),compress_type=ZIP_DEFLATED)
print('Compared',len(list(combinations(names,2))),'pairs.',len(groups),'cross-surah groups.',len(counts),'nonempty pair/position/length combinations.')
print('Three-word links:',sum(m==3 and w==3 for a,b,m,w in counts),'whole:',sum(m==0 for a,b,m,w in counts))
