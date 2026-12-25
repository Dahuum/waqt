# Moroccan Warsh repetition map

[Search all ayat offline](ayah-pairs.zip) by opening search.html after extraction. See [search modes, source audit and pair format](../RETRIEVAL.md).

Open **whole-ayat.csv** for all 90 repeated whole-ayah groups. Open **repeats.csv** in a spreadsheet to filter by position, number of words or number of matching ayat. In the location columns, `4:43 @ 20` means the phrase starts on the twentieth word of An-Nisa 43, using this Moroccan Warsh edition.

Each row represents one sequence that occurs in at least two distinct ayat. The Arabic sample shows the first instance. The comparison preserves base letters and ignores vowel marks, elongation marks, recitation symbols and verse numbers. Words are separated by whitespace or punctuation. Attached prefixes remain attached. No comparison crosses an ayah boundary. Repeated and overlapping matches within an ayah count as occurrences.

| Match | Groups | What matches |
| --- | ---: | --- |
| whole | 90 | Complete wording, covering 252 ayat |
| opening | 2,866 | First N words of each ayah |
| ending | 3,555 | Last N words of each ayah |
| anywhere | 30,865 | N consecutive words at any position, including the beginning and end |

The categories overlap. A repeated full ayah can also match all three other categories. The longest repeated sequence is 24 words. These are matches of letters, without any claim about meaning, vocalization or recitation.

**repeats.jsonl** contains the same groups as machine-readable records. Each location is a pair containing the surah and ayah reference and the one-based starting word. **verses.jsonl** contains the original ayat and their page and review locations. **manifest.json** identifies the edition and checksums for the original corpus and the verse export.

Source © 2026 Noureddine El-Ahmadi, [Moroccan Muhammadi v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Awdah adapted the metadata, extracted sample phrases and calculated matches. Full verse lines are preserved in the verse export.
