# Awdah · Warsh letter index

## Implementation plan

1. Freeze the edition, inspect its Unicode inventory and record exceptions without editorial changes. Preserve the original UTF-8 order, including whitespace and line feeds.
2. Build an offline SQLite database with verse, word, letter, mark and source-character positions. Link each position to one thumn even where an ayah spans two. Keep verse numbers and display-only headings out of lexical counts.
3. Verify every character, parent link, boundary and word span. Reconstruct the pinned file byte for byte. Cross-check counts with a separate implementation, including rare signs, prefixes, the twelve split ayat and malformed input. Reject invalid builds before publication.
4. Make the data available as a portable archive with documented SQL queries and CSV summaries. Add a local letter explorer to Read without shipping a second large copy of the text. Check Swift results against the independently generated counts.
5. Keep this edition versioned. Treat a changed source as a new edition, with a reviewed mapping before carrying over saved references. Preserve the existing signed app identity, offline reading and widget data separation.

## Counting contract

The edition is Moroccan Muhammadi Warsh v1.0.0. Its 6,214 source lines include 77,431 orthographic words, 325,147 base letters and 323,230 combining marks. These are counts of encoded writing for this resource. They do not measure sounds, pronunciation, roots or a universal canonical letter total.

- **Character** means one Unicode scalar. Original scalar order is authoritative. No normalization, whitespace cleanup or editorial correction occurs. The database includes each final LF. The additional basmala headings shown by the reader are excluded.
- **Letter** means a Unicode Lo base in the pinned file. There are 35 distinct base code points. Preserve distinctions including bare alif, alif with hamza above or below, independent hamza, ta marbuta, and yeh barree. Combining hamza, dagger alif and shadda remain separate marks. Shadda adds no extra base. Small waw and small yeh are modifier letters, counted separately, as is tatweel.
- **Unit** means one base followed by all characters up to the next base or word boundary. This positional grouping preserves raw writing including tatweel and annotations. It makes no linguistic claim that each sign applies to the preceding letter. The scalar table supports alternate analyses.
- **Word** is a contiguous source token excluding spaces, line feeds, division and sajda signs, the verse-number ornaments and digits, and the underscore at 2:139. Attached prefixes stay attached. The underscore survives as its own scalar. There are 15,073 distinct base spellings and 22,546 distinct written tokens including their marks.
- **Location** uses one-based surah, ayah, global verse ID (gid), thumn, hizb, juz, word and letter numbers. Page references are 3–640 in this edition. In the twelve split ayat, the division sign starts the new thumn. Each word and letter has exactly one location. Do not infer section boundaries by counting signs.
- **Offsets** are zero-based. The global scalar index is pos. Each start is inclusive and stop is exclusive. A verse excludes its LF from its text and span. That LF belongs to the same gid in scalars. byte_start is the original UTF-8 byte offset. Use the ordered scalar rows for lossless reconstruction.

## Use the files

Open warsh.sqlite read-only in a SQLite client. Start with letter-queries.sql. The database exposes letter_locations and character_locations for common joins. The underlying tables are inventory, surahs, sections, verses, words, letters, scalars and metadata. The schema and edition digest are in the archive.

For spreadsheet analysis use letters.csv for base counts, inventory.csv for every encoded character, letter-units.csv for combinations of a base with its following signs, vocabulary.csv for base spellings and word-forms.csv for marked forms. Files named by-*.csv are sparse frequency tables. An omitted letter has frequency zero. by-gid.csv uses the global verse number. For split ayat, distinct ayah counts by section are not additive. Occurrences are additive.

Rebuild with Python 3 from the repository root.

```sh
python3 -B Scripts/build-letters.py
python3 -B Scripts/verify_letters.py build/letters/warsh.sqlite
```

The builder checks the pinned source digest, builds a temporary database and verifies all rows before replacing the output. Files are in build/letters. No personal app data is accessed.

Source © 2026 Noureddine El-Ahmadi, [Moroccan Muhammadi v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Awdah preserved the Arabic lines and adapted structural metadata into a positional index and statistical summaries.

## Query without SQL

Unzip the archive and open a terminal in the extracted folder. These examples use the included read-only Python tool. It prints CSV to standard output and counts to standard error. A limit affects only printed rows.

```sh
python3 warsh-query.py --verse 2:139
python3 warsh-query.py --letter م --surah 1
python3 warsh-query.py --letter ل --position initial --with-mark U+0651 --limit 10
python3 warsh-query.py --character U+0651 --juz 30 --limit 5
python3 warsh-query.py --word الله --limit 5
python3 warsh-query.py --letter ب --position final --hizb 2 > final-ba.csv
```

Letter position is within the written word. A one-letter word is both initial and final. The word option compares the exact base spelling, ignoring marks and retaining attached prefixes. A verse query returns one row per base. For the full scalar stream use character_locations in SQL. Use the section filters individually or together. With the repository checkout, add `--db build/letters/warsh.sqlite` when running Scripts/warsh-query.py.

## iPhone and iPad

Open Read → Letter explorer. Choose a form, optionally narrow to one surah and select an ayah. Expand a word for the base units and their Unicode codes. The magnifier in the normal reader also links to Word and letter details. The app computes counts on device when first requested. Its release tests compare the Swift counts for every form in every ayah against SQLite, and check word boundaries against the reader.

The research archive is independent of the installed app. Neither recordings nor personal progress enter it. To run the archive, corruption and query tests after building, use `python3 -B Tests/verify-letter-index.py`.

## Trace a number in either direction

In Awdah open **Read → Letter explorer → Find by letter or word number**. Enter a one-based position in this edition with Western or Arabic digits. The result links to the original ayah and the complete word breakdown. This counts written bases with the rules above.

The archive includes three range tables. All endpoints are inclusive.

- `surah-ranges.csv` lists the first and last global ayah, word and letter IDs for each of the 114 surahs.
- `gid-ranges.csv` gives the corresponding bounds for each of the 6,214 ayat.
- `word-addresses.csv` maps all 77,431 word IDs to their ayah, ordinal in the ayah, first and last base-letter IDs, surah, local ayah, page, thumn, hizb and juz.

A word’s section is authoritative at the 12 boundaries inside ayat. The reader retains only cumulative start positions for reverse lookup. The test suite resolves every letter against the independently built word-address table. Corpus checksums protect this edition from accidental changes to the bundled text or cue list. They cannot establish the correctness of the upstream edition.
