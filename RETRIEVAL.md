# Awdah · Moroccan Warsh concordance

## What works today

The source of display text is the pinned Moroccan Muhammadi Warsh resource. All 6,214 ayat have a one-based global ID within this edition. Read accepts a surah name, a Warsh reference such as 55:11 or ٥٥:١١, and Arabic word sequences. A reference goes directly to the verse without building the phrase index. The first phrase lookup builds an in-memory index on a separate actor. Later searches reuse it. Search is debounced and cancelled results cannot replace the current query.

## Counting rules

All counts come from the bundled edition. Each occurrence starts at a specific word position. A repeated phrase inside one ayah can have several occurrences, including overlapping ones. The ayah and surah counters count distinct locations. Each ayah appears once, even if it spans two thumns. Only the text in the source is indexed. The extra opening headings shown in the reader are excluded.

Both modes match consecutive whole words within one ayah. Attached prefixes remain part of the word. Neither mode performs stemming or interpretation.

- **Same letters** preserves base Arabic letters including hamza forms. Vowel marks, dagger alif, tatweel and recitation annotations do not contribute letters. This is a spelling count and does not distinguish different vocalizations.
- **Flexible** also groups selected letter variants including alif forms and allows some dagger alifs to match a typed full alif. This can merge different spellings. Use it to find passages when unsure how a word is written.

Choose a surah in Show to narrow the results. The number beside each surah is its occurrence count. Yellow marks locate matches in the original Arabic. For example, ربكما تكذبان has 31 occurrences in 31 ayat of Ar-Rahman in this source.

The magnifier next to an ayah finds other ayat sharing three or more consecutive normalized words. It highlights one longest shared run per result, with the longest runs first and Quran order for ties. This measures common wording, without classifying meaning or certifying mutashabihat.

## Repetition map

Open **Read → Repeated wording** for the entire edition. Use the magnifier beside any ayah and choose **Explore repeats in this ayah** to restrict groups to ones containing it. Select a whole ayah or a run of 1–24 words at the beginning, ending or anywhere. The map requires the same letters and at least two distinct ayat. Search also offers these positions for typed text and includes unique results.

See [the counts and counting rules](Reference/README.md), [all repeated whole ayat](Reference/whole-ayat.csv) and [the full export](Reference/warsh-repeats.zip).

## Rebuild the dataset

Run from the repository root with Python 3.

```sh
python3 -B Scripts/warsh-corpus.py
python3 -B Scripts/widget-cues.py
python3 -B Scripts/map-repeats.py
python3 -B Scripts/pack-repeats.py
```

The first command creates `build/warsh-corpus/verses.jsonl` and `manifest.json`. Keep the two files together. The export contains only the public text and its metadata. It is excluded from the app bundle. IDs include edition, surah and ayah. Each record includes the untouched Arabic line, page reference, both surah names, global ID, adjacent IDs within that surah and an array of thumn, hizb and juz locations. Twelve records belong to two thumns. Reconstruct practice slices via the existing WarshText split marker logic. The second command checks the 480 widget excerpts against the same source. Pass `--generate` to rebuild excerpts after a reviewed edition update.

Source © 2026 Noureddine El-Ahmadi, [Moroccan Muhammadi v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Metadata is adapted. Widget prompts contain selected opening words.

## Future index tools

1. Select part of an ayah to search directly from the reader.
2. Compare two passages and highlight the first word where their endings diverge.
3. Filter by juz, hizb and page. Show both thumn references at split ayat and count each occurrence once.


## Release checks

Run `Scripts/check-release.sh` on macOS. The checks cover self-lookup of all 6,214 ayat, Arabic numerals, passage boundaries, repeated phrases, multiple occurrences within one ayah, spelling differences, verse highlighting offsets, page coverage and split memberships.
