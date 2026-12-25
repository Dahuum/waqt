"""Build a portable all-pairs index from the verified letter database."""
import collections, hashlib, json, sqlite3, subprocess, zipfile
from warsh_source import root, digest, lines, surahs
from letter_index import WORD, BASE

out = root/'build'/'letters'
db = sqlite3.connect((out/'warsh.sqlite').as_uri()+'?mode=ro', uri=True)
rows = [[] for _ in lines]
refs = []
for gid, surah, ayah, text in db.execute('select gid,surah,ayah,text from verses order by gid'):
    assert gid == len(refs)+1 == surahs[surah-1]+ayah-1 and text == lines[gid-1]
    refs.append(f'{surah}:{ayah}')
for gid, spelling in db.execute('select gid,spelling from words order by word_id'):
    rows[gid-1].append(spelling)
assert len(refs)==len(rows)==6214 and sum(map(len,rows))==77431
for line,row in zip(lines,rows):
    assert row == [s for w in WORD.findall(line) if (s:=''.join(BASE.findall(w)))]
vocab = {}
data = ''.join(' '.join(str(vocab.setdefault(w,len(vocab))) for w in r)+'\n' for r in rows)
exe = out/'ayah-pairs'
subprocess.run(['c++','-std=c++17','-O3',root/'Scripts'/'ayah-pairs.cpp','-o',exe],check=True)
matrix = subprocess.run([exe],input=data.encode(),stdout=subprocess.PIPE,check=True).stdout
assert len(matrix)==len(rows)*(len(rows)-1)//2
expected = sum(v*(v-1)//2 for v in collections.Counter(map(tuple,rows)).values())
same_length = collections.defaultdict(list)
observed = 0
for i,row in enumerate(rows):
    offset = i*(i-1)//2
    observed += sum(matrix[offset+j]==len(row) for j in same_length[len(row)])
    same_length[len(row)].append(i)
assert observed == expected
assert hashlib.sha256(matrix).hexdigest() == '4f0a67441b2c326bd7a627214fec0676d62163e16c7f3b588c93e113ed0a457d'
(out/'pairs.bin').write_bytes(matrix)
meta = dict(sha256=digest, matrix_sha256=hashlib.sha256(matrix).hexdigest(),
            refs=refs,words=rows,text=lines,credit=dict(db.execute('select * from metadata')))
embedded = json.dumps({k:meta[k] for k in ['words','text','refs']},ensure_ascii=False).replace('<',r'\u003c')
viewer = (root/'Scripts/ayah-search.html').read_text().replace('__EDITION__',embedded)
with zipfile.ZipFile(out/'ayah-pairs.zip','w') as z:
    for name,raw in [('search.html',viewer.encode()),('pairs.bin',matrix),('edition.json',json.dumps(meta,ensure_ascii=False).encode()),
                     ('search.py',(root/'Scripts'/'pair-search.py').read_bytes())]:
        z.writestr(zipfile.ZipInfo(name),raw,compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
print(len(matrix),'pairs checked',collections.Counter(matrix).most_common(5),meta['matrix_sha256'])
