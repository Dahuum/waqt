"""Independent, streaming verification of a Warsh letter database, opened read-only."""
from collections import Counter
from itertools import zip_longest
from pathlib import Path
import sqlite3
import sys
import unicodedata as ud
from warsh_source import array, digest, lines, names, raw, splits, starts, surahs

def check(value, detail):
    if not value:
        raise ValueError(detail)

def validate(db):
    check(db.execute('PRAGMA integrity_check').fetchall() == [('ok',)],'SQLite integrity')
    check(db.execute('PRAGMA foreign_key_check').fetchone() is None,'Foreign keys')
    check(db.execute("SELECT value FROM metadata WHERE key='source_sha256'").fetchone() == (digest,), 'Edition')
    check(db.execute('SELECT * FROM surahs ORDER BY surah').fetchall() ==
          list(zip(range(1,115),names,array('arabic'))),'Surah metadata')
    check(db.execute('SELECT * FROM sections ORDER BY thumn').fetchall() ==
          [(i+1,i//8+1,i//16+1) for i in range(480)],'Review sections')
    inventory = Counter(raw.decode())
    glyphs = {}
    for cp,glyph,name,category,kind,n in db.execute('SELECT * FROM inventory'):
        check(chr(cp)==glyph and ud.category(glyph)==category and
              ud.name(glyph,'LINE FEED')==name and inventory[glyph]==n,'Inventory')
        check((kind=='letter') == (category=='Lo') and (kind=='mark') == (category=='Mn'),'Letter definition')
        glyphs[cp] = glyph
    check(set(glyphs.values())==set(inventory),'Missing character')
    # No tokenization or offset functions from the builder are used here.
    scalars = iter(db.execute('SELECT * FROM scalars ORDER BY pos'))
    letters = iter(db.execute('SELECT * FROM letters ORDER BY letter_id'))
    words = iter(db.execute('SELECT * FROM words ORDER BY word_id'))
    pages = array('pageStarts')
    rebuilt = bytearray()
    pos = wid = lid = cuts = 0
    page, surah, thumn = 3,1,1
    for gid,(line,verse) in enumerate(zip_longest(lines,db.execute('SELECT * FROM verses ORDER BY gid')),1):
        check(line is not None and verse is not None,'Verse count')
        if surah < 114 and gid==surahs[surah]:
            surah += 1
        if gid==pages[page-2]:
            page += 1
        if gid==starts[thumn] and thumn+1 not in splits:
            thumn += 1
        ayah = gid-surahs[surah-1]+1
        check(line.endswith(f'﴿{ayah}﴾') and verse==(gid,surah,ayah,page,pos,pos+len(line),line),f'Verse {gid}')
        nword = 0
        active = False
        for c in line+'\n':
            if c=='۞' and gid==starts[thumn] and thumn+1 in splits:
                thumn += 1
                cuts += 1
            is_base = ud.category(c)=='Lo'
            in_word = is_base or ud.category(c) in ('Mn','Lm')
            if active and (not in_word or is_base):
                check(unit_stop==pos,'Letter stop')
            if not in_word and active:
                check(word_stop==pos and ''.join(spelling)==key,'Spelling or word stop')
            if in_word and not active:
                check(is_base,'Unattached annotation')
                wid += 1
                nword += 1
                letter_number = 0
                spelling = []
                word = next(words)
                word_stop,key = word[5],word[7]
                check(word[:5]==(wid,gid,nword,thumn,pos) and
                      word[6]==line[pos-verse[4]:word_stop-verse[4]],f'Word {wid}')
            if is_base:
                lid += 1
                letter_number += 1
                spelling.append(c)
                letter = next(letters)
                unit_stop = letter[4]
                check(letter[:4]==(lid,wid,letter_number,pos) and letter[5]==ord(c) and
                      letter[6]==line[pos-verse[4]:unit_stop-verse[4]],f'Letter {lid}')
            active = in_word
            row = next(scalars)
            check(row==(pos,len(rebuilt),gid,thumn,wid if active else None,lid if active else None,ord(c)),
                  f'Scalar {pos} at ayah {gid}')
            rebuilt.extend(glyphs[row[-1]].encode())
            pos += 1
    check(all(next(it,None) is None for it in (words,letters,scalars)), 'Extra rows')
    check(rebuilt==raw,'Source reconstruction')
    check((pos,wid,lid,cuts,thumn,page,surah)==(761419,77431,325147,12,480,640,114),'Corpus totals')
    print(f'Verified {pos:,} scalars, {wid:,} words, {lid:,} letters, {cuts} internal boundaries and {len(rebuilt):,} original bytes.')

def verify(path):
    db = sqlite3.connect(path.resolve().as_uri()+'?mode=ro',uri=True)
    try:
        validate(db)
    finally:
        db.close()

if __name__=='__main__':
    verify(Path(sys.argv[1]))
