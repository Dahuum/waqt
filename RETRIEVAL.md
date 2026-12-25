# Awdah · Moroccan Warsh concordance

## What works today

The source of display text is the pinned Moroccan Muhammadi Warsh resource. All 6,214 ayat have a one-based global ID within this edition. Read accepts a surah name, a Warsh reference such as 55:11 or ٥٥:١١, and Arabic word sequences. A reference goes directly to the verse without building the phrase index. The first phrase lookup builds an in-memory index on a separate actor. Later searches reuse it. Search is debounced and cancelled results cannot replace the current query.

## Counting rules

All counts come from the bundled edition. Each occurrence starts at a specific word position. A repeated phrase inside one ayah can have several occurrences, including overlapping ones. The ayah and surah counters count distinct locations. Each ayah appears once, even if it spans two thumns. Only the text in the source is indexed. The extra opening headings shown in the reader are excluded.

Flexible and Same letters search consecutive whole words. Attached prefixes remain part of the word. In the library’s Anywhere search, a separate Across ayat section shows phrases spanning consecutive ayat of one surah. Those matches are excluded from the single-ayah counts and filters. A result opens at its first ayah. No search performs stemming or interpretation.

- **Inside word** finds a base-letter sequence even within an attached word. Overlaps count individually. A word containing multiple occurrences is highlighted once. For example, الله has 2,153 whole-word matches under Same letters and 2,556 matches under Inside word.

- **Same letters** preserves base Arabic letters including hamza forms. Vowel marks, dagger alif, tatweel and recitation annotations do not contribute letters. This is a spelling count and does not distinguish different vocalizations.
- **Flexible** also groups selected letter variants including alif forms and allows some dagger alifs to match a typed full alif. This can merge different spellings. Use it to find passages when unsure how a word is written.

Choose a surah in Show to narrow the results. The number beside each surah is its occurrence count. Yellow marks locate matches in the original Arabic. For example, ربكما تكذبان has 31 occurrences in 31 ayat of Ar-Rahman in this source.

By default, the magnifier next to an ayah finds other ayat sharing three or more consecutive normalized words. It highlights one longest shared run per result, with the longest runs first and Quran order for ties. This measures common wording, without classifying meaning or certifying mutashabihat.

Choose **In order** in the Match menu to allow intervening words. The threshold counts shared words in order with the same base spelling. An occurrence can be used only once. Results are ranked by twice the longest common subsequence length divided by the combined word count. Ties use the shared count, then edition order. One valid alignment is highlighted. A score of 100% indicates identical base word sequences and may include differences in marks.

## Offline ayah index

[Download the complete pair index and search tools](Reference/ayah-pairs.zip). Extract the files together and open search.html. The viewer supports similarity, consecutive words, opening, ending, whole ayah, letter fragments and literal marked text in source order. Literal mode includes punctuation. The browser highlights matching words and searches within one ayah at a time.

The companion Python script accepts a reference, a phrase or a letter fragment. Add --limit 0 for every hit. Locations are one-based. A phrase result gives first reference, first word, last reference and last word. Use --across for phrases spanning ayat in one surah.

```sh
python3 search.py --similar 55:11 --minimum 2
python3 search.py --phrase 'العلمين الرحمن' --across
python3 search.py --inside 'الله' --limit 0
```

The binary table stores 19,303,791 counts as unsigned bytes. For zero-based ayah offsets i < j, read byte j*(j-1)/2+i. The diagonal equals the ayah word count. edition.json includes the matching references, words, display text, source attribution and checksums. The app calculates a row on demand. The binary stays outside the app.

## Edition verification

Run `python3 -B Scripts/audit-edition.py` to compare the display text, references, pages and all thumn coverage against the pinned data. On first run it downloads three checksum-verified files to build/upstream. It never writes to Resources. This checks fidelity to that dataset. Independent review against an authoritative Moroccan printed mushaf remains necessary.

The upstream auxiliary text_simple field contains 112 extra opening headings, 89 partial. After excluding these, the auxiliary field omits a written ي relative to display text in 2:176, 3:79, 4:162 and 39:66. The upstream metadata flags all four as spelling_prefer_lawh. Indexes are derived from the original display text. The thumn offset in global ayah 240 points to whitespace immediately before the division marker. The reader splits at the marker.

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
python3 -B Scripts/connection-map.py
python3 -B Scripts/build-letters.py
# Requires a C++17 compiler supporting unsigned __int128, such as Apple Clang.
python3 -B Scripts/ayah-pairs.py
```

The first command creates `build/warsh-corpus/verses.jsonl` and `manifest.json`. Keep the two files together. The export contains only the public text and its metadata. It is excluded from the app bundle. IDs include edition, surah and ayah. Each record includes the untouched Arabic line, page reference, both surah names, global ID, adjacent IDs within that surah and an array of thumn, hizb and juz locations. Twelve records belong to two thumns. Reconstruct practice slices via the existing WarshText split marker logic. The second command checks the 480 widget excerpts against the same source. Pass `--generate` to rebuild excerpts after a reviewed edition update.

Source © 2026 Noureddine El-Ahmadi, [Moroccan Muhammadi v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Metadata is adapted. Widget prompts contain selected opening words.

## Direct search and comparison

Tap one or two words in **Search words from this ayah**. The range uses the inclusive endpoints in either tap order and searches the original base letters. For a crossing match, location filters use the first word. Whole-ayah counts remain unique, even for the 12 split ayat.

**Compare ayat** aligns whole words using a longest common subsequence. Gaps show substitutions, insertions or omissions. In a gap with several words on each side, letter comparison pairs them in order. Multiple alignments can be valid where words repeat. The default compares base code points. Include marks compares the original scalar sequences within each word, including annotations. Neither mode changes the original text.

The practice prompt shows up to six original words before the first difference. When the difference starts at the opening, only the reference is given. With matching wording the prompt asks for the next ayah, never crossing a surah boundary. Local pair history is separate from self-grades, listener milestones and backup snapshots.

## Offline surah map

[Download the viewer and CSV](Reference/surah-map.zip). Unzip and open surah-map.html. The source text is embedded. The viewer and app count a sequence once for each unordered pair of different surahs sharing it. A sequence present in three surahs creates three links. The CSV lists positive counts only. Zero rows are implicit. Of 6,441 possible pairs, 2,467 share a three-word run anywhere and 63 share a whole ayah under the base-letter rule. The map does not assign meanings or certify matches for teaching.

Regenerate with the commands above. For a browser check, install playwright-core in a development environment, set CHROMIUM_PATH to a local Chromium executable and run `node Tests/surah-map.cjs`. This verifies every cross-surah phrase position and checks that highlights preserve the text.

## Release checks

Run `Scripts/check-release.sh` on macOS. The checks cover self-lookup of all 6,214 ayat, Arabic numerals, passage boundaries, repeated phrases, multiple occurrences within one ayah, spelling differences, verse highlighting offsets, page coverage and split memberships.

The pair generator checks every score by both bit-vector and increasing-position algorithms. Swift checks every pair against the generated matrix, tests both sides of every ayah boundary and compares all single-letter fragment counts with the letter catalog. For the browser test, unzip the generated archive into build/pairtest and run `node Tests/ayah-search.cjs` with the same Chromium setup as the surah map.
