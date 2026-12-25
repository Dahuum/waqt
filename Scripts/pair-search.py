"""Offline Moroccan Warsh search. Uses only the Python standard library."""
import argparse
import hashlib
import json
from pathlib import Path
import re

root = Path(__file__).resolve().parent
data = json.loads((root/'edition.json').read_text(encoding='utf-8'))
refs, rows = data['refs'], data['words']
parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group(required=True)
mode.add_argument('--similar', metavar='55:11')
mode.add_argument('--phrase', help='Whole words, ignoring marks')
mode.add_argument('--inside', help='Base letters anywhere within one word')
parser.add_argument('--across',action='store_true',help='Allow phrases across ayat within a surah')
parser.add_argument('--minimum',type=int,default=1,help='Minimum shared words for similarity')
parser.add_argument('--limit',type=int,default=20,help='0 shows all hits')
args=parser.parse_args()
if args.limit<0 or args.minimum<1 or (args.across and not args.phrase):
    parser.error('Invalid limit, minimum or boundary option')
hits=[]
if args.similar:
    if args.similar not in refs:
        parser.error('Unknown Warsh reference')
    m=(root/'pairs.bin').read_bytes()
    if hashlib.sha256(m).hexdigest()!=data['matrix_sha256']:
        raise ValueError('Index checksum failed')
    i=refs.index(args.similar)
    ranked=[]
    for j,row in enumerate(rows):
        if i==j:
            continue
        a,b=sorted((i,j))
        count=m[b*(b-1)//2+a]
        if count>=args.minimum:
            ranked.append((-2*count/(len(rows[i])+len(row)),-count,j))
    for score,count,j in sorted(ranked):
        hits.append((refs[j],-count,format(-score,'.2%'),data['text'][j]))
else:
    terms=[re.sub('[ـً-ٰٟۖ-ۭ]','',x) for x in (args.phrase or args.inside or '').split()]
    if not terms or any(not re.fullmatch('[ء-غف-يٱیے]+',x) for x in terms):
        parser.error('Enter Arabic words in the base spelling of this edition')
    if args.inside and len(terms)!=1:
        parser.error('Use one fragment')
    tokens=[]
    for ref,row in zip(refs,rows):
        for pos,word in enumerate(row,1):
            if args.inside:
                start=word.find(terms[0])
                while start>=0:
                    hits.append((ref,'word',pos,'letter',start+1,word))
                    start=word.find(terms[0],start+1)
            else:
                tokens.append((word,ref,pos))
    for i in range(len(tokens)-len(terms)+1):
        if tokens[i][0]!=terms[0]:
            continue
        chunk=tokens[i:i+len(terms)]
        _,first,start=chunk[0]
        _,last,end=chunk[-1]
        if first!=last and (not args.across or first.split(':')[0]!=last.split(':')[0]):
            continue
        if [t[0] for t in chunk]==terms:
            hits.append((first,start,last,end))
print(len(hits),'matches')
for hit in hits[:args.limit or None]:
    print(*hit,sep='\t')
