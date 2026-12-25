"""Regenerate, verify and atomically publish the research database and summary files."""
import csv
from hashlib import sha256
import json
from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from letter_index import build
from verify_letters import verify
from warsh_source import root

def report(db, folder):
    def export(filename, query):
        with (folder/filename).open('w', encoding='utf-8-sig', newline='') as f:
            writer = csv.writer(f, lineterminator='\n')
            rows = db.execute(query)
            writer.writerow([d[0] for d in rows.description])
            writer.writerows(rows)
    export('inventory.csv', """SELECT printf('U+%04X',cp) AS code,
           CASE kind WHEN 'line_feed' THEN '[LF]' WHEN 'space' THEN '[space]' ELSE glyph END AS symbol,
           name,category,kind,frequency FROM inventory ORDER BY cp""")
    export('letters.csv', """SELECT i.glyph,printf('U+%04X',i.cp) AS code,i.name,count(*) AS occurrences,
           count(distinct word_id) AS words,count(distinct gid) AS ayat,count(distinct surah) AS surahs,
           sum(l.ordinal=1) AS word_initial,sum(l.stop=w.stop) AS word_final
           FROM letters l JOIN words w USING(word_id) JOIN verses v USING(gid) JOIN inventory i ON i.cp=l.cp
           GROUP BY i.cp ORDER BY i.cp""")
    for scope in ['surah','gid','page','thumn','hizb','juz']:
        export('by-'+scope+'.csv',f"""SELECT {scope},glyph,count(*) AS occurrences,
           count(distinct word_id) AS words,count(distinct gid) AS ayat
           FROM letter_locations GROUP BY {scope},glyph ORDER BY {scope},glyph""")
    export('word-addresses.csv',"""SELECT w.word_id,w.gid,w.ordinal,min(l.letter_id) AS first_letter,
           max(l.letter_id) AS last_letter, v.surah,v.ayah,v.page,w.thumn,s.hizb,s.juz
           FROM words w JOIN letters l USING(word_id) JOIN verses v USING(gid)
           JOIN sections s USING(thumn) GROUP BY w.word_id ORDER BY w.word_id""")
    for scope in ('gid','surah'):
        export(scope+'-ranges.csv',f"""SELECT {scope},min(gid) AS first_ayah_id,max(gid) AS last_ayah_id,
               min(word_id) AS first_word,max(word_id) AS last_word,
               min(letter_id) AS first_letter,max(letter_id) AS last_letter,
               count(distinct word_id) AS words,count(*) AS letters
               FROM letter_locations GROUP BY {scope} ORDER BY {scope}""")
    export('vocabulary.csv',"""SELECT spelling,count(*) AS occurrences,count(distinct gid) AS ayat,
           min(gid) AS first_gid FROM words GROUP BY spelling ORDER BY occurrences DESC,spelling""")
    export('word-forms.csv',"""SELECT spelling,text AS written_form,count(*) AS occurrences
           FROM words GROUP BY spelling,text ORDER BY spelling,occurrences DESC,text""")
    export('letter-units.csv',"""SELECT i.glyph AS base,l.unit,count(*) AS occurrences
           FROM letters l JOIN inventory i USING(cp) GROUP BY l.cp,l.unit ORDER BY l.cp,occurrences DESC,l.unit""")
    manifest = dict(db.execute('SELECT * FROM metadata'))
    manifest['counts'] = dict(db.execute('SELECT kind,sum(frequency) FROM inventory GROUP BY kind'))
    manifest['files'] = {p.name:sha256(p.read_bytes()).hexdigest() for p in sorted(folder.iterdir())}
    (folder/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')

def main():
    out = root/'build'/'letters'
    out.mkdir(exist_ok=True,parents=True)
    with TemporaryDirectory(dir=out) as tmp:
        folder = Path(tmp)
        path = folder/'warsh.sqlite'
        build(path)
        verify(path)
        db = sqlite3.connect(path.resolve().as_uri()+'?mode=ro',uri=True)
        try:
            report(db,folder)
        finally:
            db.close()
        archive = folder/'warsh-letters.zip'
        with ZipFile(archive,'w') as z:
            for item in sorted(folder.iterdir()):
                if item != archive:
                    z.writestr(ZipInfo(item.name),item.read_bytes(),compress_type=ZIP_DEFLATED)
            for item in [root/'LETTER_INDEX.md',root/'Scripts/letter-schema.sql',root/'Scripts/letter-queries.sql',root/'Scripts/warsh-query.py']:
                z.writestr(ZipInfo(item.name),item.read_bytes(),compress_type=ZIP_DEFLATED)
        with ZipFile(archive) as z:
            if z.testzip() is not None:
                raise ValueError('Archive verification failed')
        for item in folder.iterdir():
            if item != archive:
                item.replace(out/item.name)
        archive.replace(out/archive.name)
        print(out/archive.name)

if __name__=='__main__':
    main()
