"""Build or verify one opening cue per thumn against the pinned Warsh corpus."""
import bisect
import sys
from warsh_source import root, lines, starts, surahs, names, splits

cues = []
used = set()
for thumn, (start, end) in enumerate(zip(starts, starts[1:]), 1):
    choices = []
    for verse in range(start + int(thumn in splits), end):
        words = lines[verse - 1].split()
        if '۞' in lines[verse - 1] or len(words) < 5:
            continue
        cue = ' '.join(words[:2])
        if not lines[verse - 1].startswith(cue + ' '):
            continue
        choices.append((cue in used, abs(len(cue) - 19), verse, cue))
    _, _, verse, cue = min(choices)
    used.add(cue)
    surah = bisect.bisect_right(surahs, verse) - 1
    reference = f"{names[surah]} {verse - surahs[surah] + 1}"
    cues.append(f"{verse}\t{reference}\t{cue}\n")
assert len(cues) == 480
target = root / 'Resources/WarshCues.tsv'
if sys.argv[1:] == ['--generate']:
    target.write_text(''.join(cues))
assert target.read_text() == ''.join(cues), 'Widget cues are stale'
print('Verified 480 Warsh opening cues and their references.')
