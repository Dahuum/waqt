"""Check hand-translated interface copy without touching Quran text."""
import json
import re
from pathlib import Path

catalog = json.loads(Path('Resources/Localizable.xcstrings').read_text())
assert catalog['sourceLanguage'] == 'en'
strings = catalog['strings']
assert {'Today', 'Read', 'My Quran', 'Salat', 'Recovery overview', 'My reminders', 'Quran shortcuts', 'Daily review', 'Finish the ayah'} <= strings.keys()
for key, record in strings.items():
    for language in ('ar','fr'):
        unit = record['localizations'][language]['stringUnit']
        value = unit['value']
        assert value.strip() and unit['state'] == 'translated', (key, language)
        assert re.findall(r'%[a-zA-Z@]+', key) == re.findall(r'%[a-zA-Z@]+', value), (key, language)
print(f'{len(strings)} interface keys checked in French and Arabic')
reader = Path('App/QuranReader.swift').read_text()
for prompt in re.findall(r'\.searchable\(.*?prompt: "([^"]+)"', reader):
    assert prompt in strings, prompt
assert '%lld ayat' in strings
for language in ('en-US', 'ar-SA'):
    terms = Path('AppStore', language, 'keywords.txt').read_text().strip()
    words = terms.split(',')
    assert 0 < len(terms.encode()) <= 100, language
    assert len(set(words)) == len(words) and all(w.strip() == w and w for w in words), language
    if language == 'ar-SA':
        assert all(re.search('[ء-ي]', w) for w in words)
