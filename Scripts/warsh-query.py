"""Read an Awdah Warsh index. Default output is UTF-8 CSV with totals on stderr."""
import argparse
import csv
from pathlib import Path
import sqlite3
import sys

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--db',type=Path,default=Path(__file__).with_name('warsh.sqlite'))
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument('--letter',help='One written base, e.g. م')
    group.add_argument('--character',help='One source character or U+ code, including marks')
    group.add_argument('--word',help='Word with exact base spelling, e.g. الله')
    group.add_argument('--verse',help='Show the ordered base units for a reference such as 2:139')
    parser.add_argument('--position',choices=['any','initial','internal','final'],default='any')
    parser.add_argument('--with-mark',help='Restrict letter units to ones including this mark or U+ code')
    for scope in ['surah','page','juz','hizb','thumn']:
        parser.add_argument('--'+scope,type=int)
    parser.add_argument('--limit',type=int,help='Print at most this many rows. Totals still cover all matches.')
    args = parser.parse_args()
    if args.limit is not None and args.limit<0:
        parser.error('Use a nonnegative limit.')
    if args.letter is None and (args.position!='any' or args.with_mark is not None):
        parser.error('--position and --with-mark apply to --letter.')
    db = sqlite3.connect(args.db.resolve().as_uri()+'?mode=ro',uri=True)
    if db.execute('PRAGMA user_version').fetchone()[0]!=1:
        parser.error('Unsupported database version.')
    kinds = dict(db.execute('SELECT glyph,kind FROM inventory'))
    def glyph(value, allowed=None):
        if value.upper().startswith('U+'):
            try:
                value = chr(int(value[2:],16))
            except (ValueError, OverflowError):
                parser.error('Invalid Unicode code.')
        if value not in kinds or (allowed and kinds[value] not in allowed):
            parser.error('The selected character does not belong to this category in this edition.')
        return value
    fields = 'v.gid,v.surah,v.ayah,v.page,s.juz,s.hizb,s.thumn'
    where, params = [],[]
    if args.character is not None:
        fields += ',c.pos,c.byte_start,c.word_id,c.letter_id,i.name,i.glyph'
        tables = 'scalars c JOIN inventory i USING(cp) JOIN verses v USING(gid) JOIN sections s USING(thumn)'
        where.append('c.cp=?')
        params.append(ord(glyph(args.character)))
        order = 'c.pos'
    else:
        fields += ',w.ordinal AS word_in_ayah,w.text AS word'
        tables = 'words w JOIN verses v USING(gid) JOIN sections s USING(thumn)'
        if args.word is not None:
            if not args.word or any(kinds.get(c) not in ('letter','mark','small_letter','tatweel') for c in args.word):
                parser.error('Enter one word using letters from this edition.')
            key = ''.join(c for c in args.word if kinds[c]=='letter')
            if not key:
                parser.error('The word must include a base letter.')
            where.append('w.spelling=?')
            params.append(key)
            order = 'w.word_id'
        else:
            fields += ',l.ordinal AS letter_in_word,char(l.cp) AS base,l.unit,l.start,l.stop'
            tables += ' JOIN letters l ON l.word_id=w.word_id'
            order = 'l.letter_id'
            if args.verse is not None:
                parts = args.verse.split(':')
                if len(parts)!=2 or any(not p.isdecimal() or len(p)>3 for p in parts):
                    parser.error('Use surah:ayah in Moroccan Warsh numbering.')
                ref = tuple(map(int,parts))
                if not db.execute('SELECT 1 FROM verses WHERE surah=? AND ayah=?',ref).fetchone():
                    parser.error('Reference outside this edition.')
                where.append('v.surah=? AND v.ayah=?')
                params.extend(ref)
            else:
                where.append('l.cp=?')
                params.append(ord(glyph(args.letter,{'letter'})))
                if args.position!='any':
                    where.append({'initial':'l.ordinal=1','final':'l.stop=w.stop',
                                  'internal':'l.ordinal>1 AND l.stop<w.stop'}[args.position])
                if args.with_mark is not None:
                    where.append('instr(l.unit,?)>0')
                    params.append(glyph(args.with_mark,{'mark','small_letter','tatweel'}))
    for scope, column in [('surah','v.surah'),('page','v.page'),('juz','s.juz'),('hizb','s.hizb'),('thumn','s.thumn')]:
        value = getattr(args,scope)
        if value is not None:
            where.append(column+'=?')
            params.append(value)
    rows = db.execute('SELECT '+fields+' FROM '+tables+' WHERE '+' AND '.join(where)+' ORDER BY '+order,params)
    writer = csv.writer(sys.stdout,lineterminator='\n')
    writer.writerow([column[0] for column in rows.description])
    n = 0
    verses, surahs = set(), set()
    for row in rows:
        n += 1
        verses.add(row[0])
        surahs.add(row[1])
        if args.limit is None or n<=args.limit:
            writer.writerow(row)
    print(f'Occurrences: {n} | Ayat: {len(verses)} | Surahs: {len(surahs)}',file=sys.stderr)
    db.close()

if __name__=='__main__':
    main()
