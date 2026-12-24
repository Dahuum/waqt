-- Run from sqlite3 warsh.sqlite. Every SELECT works offline.
-- All written letter forms compared by their actual code point.
SELECT glyph,printf('U+%04X',cp) AS code,frequency FROM inventory
 WHERE kind='letter' ORDER BY frequency DESC;

-- Letter totals at each location. Change glyph and surah as needed.
SELECT surah,ayah,count(*) AS occurrences,count(DISTINCT word_id) AS words
 FROM letter_locations WHERE glyph='م' AND surah=1 GROUP BY surah,ayah ORDER BY ayah;

-- The actual ordered letters, their associated marks, and the original word.
SELECT word_in_ayah,word,letter_in_word,glyph,unit,start,stop
 FROM letter_locations WHERE surah=1 AND ayah=1 ORDER BY letter_id;

-- Full source, including annotations, digit characters and the trailing LF.
SELECT pos,byte_start,printf('U+%04X',cp) AS code,name,kind,word_id,letter_id
 FROM character_locations WHERE gid=1 ORDER BY pos;

-- An exact spelling with the first and last locations of each written form.
SELECT text,count(*) AS occurrences,min(gid) AS first_gid,max(gid) AS last_gid
 FROM words WHERE spelling='الله' GROUP BY text ORDER BY occurrences DESC;

-- All internal thumn boundaries, with no multiplication of letter counts.
SELECT gid,min(thumn) AS first_thumn,max(thumn) AS second_thumn
 FROM words GROUP BY gid HAVING min(thumn)<>max(thumn) ORDER BY gid;

-- A word-initial base carrying shadda anywhere in its stored unit.
SELECT surah,ayah,word_in_ayah,word,unit FROM letter_locations
 WHERE letter_in_word=1 AND instr(unit,char(0x651))>0 LIMIT 20;

-- Adjacent base-letter pairs inside the same word. Never crosses word boundaries.
SELECT char(a.cp)||char(b.cp) AS pair,count(*) AS n
 FROM letters a JOIN letters b ON b.letter_id=a.letter_id+1 AND b.word_id=a.word_id
 GROUP BY a.cp,b.cp ORDER BY n DESC LIMIT 20;
