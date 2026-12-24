"""Build an edition-bound SQLite concordance from the unmodified UTF-8 resource."""
from bisect import bisect_right
from collections import Counter
from pathlib import Path
import re
import sqlite3
import unicodedata as ud

from warsh_source import array, digest, lines, names, raw, root, splits, starts, surahs

PAGES = array("pageStarts")
BASE = re.compile('[ء-غف-يٱیے]')
WORD = re.compile(r'[^\s_۞۩﴿﴾0-9]+')
SPECIAL = {'\n':'line_feed', ' ':'space', '_':'underscore', '۞':'division', '۩':'sajda',
           'ـ':'tatweel', 'ۥ':'small_letter', 'ۦ':'small_letter', '﴿':'bracket', '﴾':'bracket'}

def kind(c):
    if c in SPECIAL:
        return SPECIAL[c]
    if BASE.fullmatch(c):
        return 'letter'
    if c.isdecimal():
        return 'digit'
    if ud.category(c) == 'Mn':
        return 'mark'
    raise ValueError(f'Unmapped character U+{ord(c):04X}')

def split_at(gid, text):
    section = bisect_right(starts, gid)
    if section in splits and gid == starts[section-1]:
        if text.count('۞') != 1 or text.index('۞') == 0:
            raise ValueError(f'Bad boundary in {gid}')
        return section, text.index('۞')
    return section, 0

def populate(db):
    db.executescript((root/'Scripts/letter-schema.sql').read_text())
    metadata = dict(edition='ma-muhammadi-warsh-v1.0.0', source_sha256=digest, schema='1',
                    attribution='© 2026 Noureddine El-Ahmadi. Original text, adapted indices.',
                    source='https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5',
                    license='https://creativecommons.org/licenses/by/4.0/')
    db.executemany('INSERT INTO metadata VALUES (?,?)',metadata.items())
    db.executemany('INSERT INTO inventory VALUES (?,?,?,?,?,?)',
        [(ord(c),c,ud.name(c,'LINE FEED'),ud.category(c),kind(c),n)
         for c,n in sorted(Counter(raw.decode()).items())])
    db.executemany('INSERT INTO surahs VALUES (?,?,?)',zip(range(1,115),names,array('arabic')))
    db.executemany('INSERT INTO sections VALUES (?,?,?)',
                   ((n+1,n//8+1,n//16+1) for n in range(480)))
    offset = byte = wid = lid = 0
    for gid,line in enumerate(lines,1):
        surah = bisect_right(surahs,gid)
        ayah = gid-surahs[surah-1]+1
        section, cut = split_at(gid,line)
        db.execute('INSERT INTO verses VALUES (?,?,?,?,?,?,?)',
                   (gid,surah,ayah,bisect_right(PAGES,gid)+2,offset,offset+len(line),line))
        parents = [(None,None)] * (len(line)+1)
        words,letters,scalars = [],[],[]
        for ordinal,m in enumerate(WORD.finditer(line),1):
            wid += 1
            base = list(BASE.finditer(line,m.start(),m.end()))
            if not base or base[0].start() != m.start() or m.start() < cut < m.end():
                raise ValueError(f'Bad token at {gid}:{ordinal}')
            words.append((wid,gid,ordinal,section-int(m.start()<cut),offset+m.start(),
                          offset+m.end(),m[0],''.join(x[0] for x in base)))
            for j,b in enumerate(base,1):
                lid += 1
                begin = b.start()
                end = base[j].start() if j < len(base) else m.end()
                letters.append((lid,wid,j,offset+begin,offset+end,ord(b[0]),line[begin:end]))
                parents[begin:end] = [(wid,lid)]*(end-begin)
        for i,c in enumerate(line+'\n'):
            scalars.append((offset+i,byte,gid,section-int(i<cut),*parents[i],ord(c)))
            byte += len(c.encode())
        db.executemany('INSERT INTO words VALUES (?,?,?,?,?,?,?,?)',words)
        db.executemany('INSERT INTO letters VALUES (?,?,?,?,?,?,?)',letters)
        db.executemany('INSERT INTO scalars VALUES (?,?,?,?,?,?,?)',scalars)
        offset += len(line)+1
    db.executescript('''
        CREATE INDEX scalar_cp ON scalars(cp);
        CREATE INDEX scalar_gid ON scalars(gid);
        CREATE INDEX letter_cp ON letters(cp);
        CREATE INDEX letter_word ON letters(word_id,ordinal);
        CREATE INDEX word_spelling ON words(spelling);
        CREATE INDEX word_thumn ON words(thumn);
        CREATE INDEX verse_page ON verses(page);
        ANALYZE;
    ''')

def build(path: Path):
    db = sqlite3.connect(path)
    try:
        db.execute('PRAGMA foreign_keys=ON')
        db.execute('PRAGMA temp_store=MEMORY')
        with db:
            populate(db)
    finally:
        db.close()
