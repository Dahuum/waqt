"""Package the public edition and a filterable concordance. Run after map-repeats.py."""
import csv
import json
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

root = Path(__file__).resolve().parents[1]
out = root / 'build' / 'warsh-corpus'
with (out/'repeats.jsonl').open(encoding='utf8') as source, (out/'repeats.csv').open('w', encoding='utf-8-sig', newline='') as target:
    writer = csv.writer(target, lineterminator='\n')
    writer.writerow(['Match', 'Words', 'First Warsh spelling', 'Occurrences', 'Distinct ayat', 'Surah:ayah @ first word','More locations','Remaining locations'])
    for line in source:
        item = json.loads(line)
        parts = [f'{ref} @ {word}' for ref,word in item['locations']]
        locations = [' · '.join(parts[i:i+1500]) for i in range(0, len(parts), 1500)]
        assert len(locations) <= 3 and max(map(len, locations)) < 32767
        locations.extend([''] * (3 - len(locations)))
        writer.writerow([item['mode'],item['words'],item['sample'],item['occurrences'],item['ayat'],*locations])
with ZipFile(out/'warsh-repeats.zip', 'w') as bundle:
    for name in ['manifest.json','verses.jsonl','whole-ayat.csv','repeats.csv','repeats.jsonl','README.md']:
        path = root/'Reference'/name if name == 'README.md' else out/name
        bundle.writestr(ZipInfo(name), path.read_bytes(), compress_type=ZIP_DEFLATED)
