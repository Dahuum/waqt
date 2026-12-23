# Awdah · Moroccan Warsh retrieval

## What works today

The source of display text is the pinned Moroccan Muhammadi Warsh resource. All 6,214 ayat have a one-based global ID within this edition. Read accepts a surah name, a Warsh reference such as 55:11 or ٥٥:١١, and Arabic word sequences. A reference goes directly to the verse without building the phrase index. The first phrase lookup builds an in-memory index on a separate actor. Later searches reuse it. Search is debounced and cancelled results cannot replace the current query.

Search strips vocalization, folds selected letter forms, and recognizes some dagger alif spellings. It matches consecutive words within one ayah. Spelling normalization can merge distinct forms. It does not find every spelling, inflection, interpretation or cross-verse continuation. Open the result to read the source. A verse's magnifier compares runs of three or more normalized words. Longer runs rank first, then Quran order. Treat them as practice suggestions. They have no teacher endorsement.

## Rebuild the dataset

Run from the repository root with Python 3.

```sh
python3 -B Scripts/warsh-corpus.py
python3 -B Scripts/widget-cues.py
```

The first command creates `build/warsh-corpus/verses.jsonl` and `manifest.json`. Keep the two files together. The export contains only the public text and its metadata. It is excluded from the app bundle. IDs include edition, surah and ayah. Each record includes the untouched Arabic line, page reference, both surah names, global ID, adjacent IDs within that surah and an array of thumn, hizb and juz locations. Twelve records belong to two thumns. Reconstruct practice slices via the existing WarshText split marker logic. The second command checks the 480 widget excerpts against the same source. Pass `--generate` to rebuild excerpts after a reviewed edition update.

Source © 2026 Noureddine El-Ahmadi, [Moroccan Muhammadi v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Metadata is adapted. Widget prompts contain selected opening words.

## Next retrieval experiments

1. **Find my place.** Use the previous matched verse and local speech tokens to retrieve candidates. Prefer the current passage. When a refrain repeats, offer references and request a few more words. Never move the cursor or grade solely on a fuzzy match.
2. **Compare similar passages.** Show shared words and the first point of divergence with original Arabic intact. Keep suggested matches separate from teacher-reviewed mutashabihat. Measure false positives using repeated phrases in Ar-Rahman and distinct endings.
3. **Search by meaning.** Build a separate vector index keyed by edition-specific IDs. Benchmark Arabic queries against the existing lexical search before shipping a model. Compare retrieval quality, size, cold-start memory, battery and latency on the oldest supported phone. Keep translation and tafsir sources independently attributed, licensed and versioned.
4. **Optional grounded explanations.** Return cited IDs and evidence from approved sources. Resolve every Quran quotation from the local bundle. Reject nonexistent IDs and edition mismatches. Keep commentary visually separate and abstain when evidence is missing. No model-generated recitation grades or rulings. Keep recordings, prayer habits and search history out of any external index.

## Release checks

Use `Scripts/check-release.sh` on macOS. Test each canonical ayah retrieving itself, negative and out-of-range references, Arabic digits, repeated phrases, page coverage and split memberships. A successful self-lookup verifies source coverage only. Before enabling semantic search, evaluate teacher-labeled questions and hard negatives, including prompts with no supported answer. Report recall at five, unsupported citations and exact quotation fidelity separately.
