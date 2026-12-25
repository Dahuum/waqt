"""Check pinned upstream display text, references and divisions. Never rewrite the mushaf."""
import json
from bisect import bisect_right
from hashlib import sha256
from urllib.request import urlopen
from letter_index import BASE, PAGES
from warsh_source import lines, root, starts, surahs, splits

url = 'https://raw.githubusercontent.com/smartmaker-devs/nuralhifz-data/4bea861db55490769e4b9952771d9e92b47732b5/data/'
cache = root/'build'/'upstream'
cache.mkdir(parents=True, exist_ok=True)

def read(name, digest):
    path = cache/name
    if path.exists():
        raw = path.read_bytes()
    else:
        with urlopen(url+name, timeout=60) as response:
            raw = response.read()
    if sha256(raw).hexdigest() != digest:
        raise ValueError(f'Unexpected upstream content for {name}')
    if not path.exists():
        path.write_bytes(raw)
    return json.loads(raw)

def check(condition, where):
    if not condition:
        raise ValueError(f'Edition mismatch at {where}')

q = read('quran_muhammadi.json','351b4239156b8361d624fa23f1f348e79aa111a16164c2f953ec69dbd649f9ff')
s = read('surahs.json','97e61f99d5d136548908c994480362947666f3445b03e537bd0fb3f091b7e4ec')
e = read('eighths.json','292106e7adf00ae7df9f2760fc75a52ae5359beaf72694e5013421dc05899c01')
check(len(q)==len(lines)==6214 and len(s)==len(surahs)==114 and len(e)==len(starts)-1==480 and starts[-1]==6215,'dimensions')
for i,record in enumerate(s):
    stop = surahs[i+1]-1 if i<113 else len(q)
    check((record['number'],record['first_verse_gid'],record['last_verse_gid'],record['verse_count']) ==
          (i+1,surahs[i],stop,stop-surahs[i]+1),f'surah {i+1}')
refs = []
differences = []
for gid,record in enumerate(q,1):
    sura = bisect_right(surahs,gid)
    aya = gid-surahs[sura-1]+1
    refs.append((sura,aya))
    check((record['gid'],record['sura'],record['aya'],record['text'],record['page_mushafma']) ==
          (gid,sura,aya,lines[gid-1],bisect_right(PAGES,gid)+2), f'{sura}:{aya}')
    display,simple = [''.join(BASE.findall(record[key])) for key in ('text','text_simple')]
    if aya==1 and sura not in (1,9):
        # The ancillary field has a partial heading in 89 records.
        check(simple.endswith(display) and simple[:-len(display)] in
              ('بسماللهالرحمنالرحيم','بسماللهالرحمن'),f'heading in {sura}')
        simple = simple[-len(display):]
    if simple != display:
        differences.append((sura,aya))
        check(record['source_decision']=='spelling_prefer_lawh' and
              display.replace('النبيين','النبين')==simple,f'spelling {sura}:{aya}')
check(differences==[(2,176),(3,79),(4,162),(39,66)],'spelling review list')
for i,record in enumerate(e):
    a = starts[i]
    stop = starts[i+1]+int(i+2 in splits) if i<479 else 6215
    covered = [(r['sura'],r['aya']) for r in record['verses_covered']]
    check(covered==refs[a-1:stop-1],f'coverage {i+1}')
    check((record['eighth_id'],record['hizb'],record['juz'],record['start']['partial_verse']) ==
          (i+1,i//8+1,i//16+1,i+1 in splits),f'divisions {i+1}')
    offset = record['start']['char_offset']
    if i+1 in splits:
        check(lines[a-1][offset:].lstrip().startswith('۞'),f'marker {i+1}')
    else:
        check(offset==0,f'offset {i+1}')
print('Upstream display text, references, pages and divisions verified. Simplified spelling differences:',differences)
