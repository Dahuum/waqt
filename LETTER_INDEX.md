# Awdah · Warsh letter index

## Implementation plan

1. Freeze the edition, inspect its Unicode inventory and record exceptions without editorial changes. Preserve the original UTF-8 order, including whitespace and line feeds.
2. Build an offline SQLite database with verse, word, letter, mark and source-character positions. Link each position to one thumn even where an ayah spans two. Keep verse numbers and display-only headings out of lexical counts.
3. Verify every character, parent link, boundary and word span. Reconstruct the pinned file byte for byte. Cross-check counts with a separate implementation, including rare signs, prefixes, the twelve split ayat and malformed input. Reject invalid builds before publication.
4. Make the data available as a portable archive with documented SQL queries and CSV summaries. Add a local letter explorer to Read without shipping a second large copy of the text. Check Swift results against the independently generated counts.
5. Keep this edition versioned. Treat a changed source as a new edition, with a reviewed mapping before carrying over saved references. Preserve the existing signed app identity, offline reading and widget data separation.
