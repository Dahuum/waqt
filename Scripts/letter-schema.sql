PRAGMA user_version=1;
CREATE TABLE metadata(key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
CREATE TABLE inventory(cp INTEGER PRIMARY KEY, glyph TEXT NOT NULL, name TEXT NOT NULL,
    category TEXT NOT NULL, kind TEXT NOT NULL, frequency INTEGER NOT NULL);
CREATE TABLE surahs(surah INTEGER PRIMARY KEY, name TEXT NOT NULL, arabic TEXT NOT NULL);
CREATE TABLE sections(thumn INTEGER PRIMARY KEY, hizb INTEGER NOT NULL, juz INTEGER NOT NULL);
CREATE TABLE verses(gid INTEGER PRIMARY KEY, surah INTEGER NOT NULL REFERENCES surahs,
    ayah INTEGER NOT NULL, page INTEGER NOT NULL, start INTEGER NOT NULL, stop INTEGER NOT NULL,
    text TEXT NOT NULL, UNIQUE(surah,ayah), CHECK(start<stop));
CREATE TABLE words(word_id INTEGER PRIMARY KEY, gid INTEGER NOT NULL REFERENCES verses,
    ordinal INTEGER NOT NULL, thumn INTEGER NOT NULL REFERENCES sections,
    start INTEGER NOT NULL, stop INTEGER NOT NULL, text TEXT NOT NULL, spelling TEXT NOT NULL,
    UNIQUE(gid,ordinal), CHECK(start<stop));
CREATE TABLE letters(letter_id INTEGER PRIMARY KEY, word_id INTEGER NOT NULL REFERENCES words,
    ordinal INTEGER NOT NULL, start INTEGER NOT NULL, stop INTEGER NOT NULL,
    cp INTEGER NOT NULL REFERENCES inventory, unit TEXT NOT NULL, CHECK(start<stop));
CREATE TABLE scalars(pos INTEGER PRIMARY KEY, byte_start INTEGER NOT NULL,
    gid INTEGER NOT NULL REFERENCES verses, thumn INTEGER NOT NULL REFERENCES sections,
    word_id INTEGER REFERENCES words, letter_id INTEGER REFERENCES letters,
    cp INTEGER NOT NULL REFERENCES inventory);
CREATE VIEW letter_locations AS
SELECT l.letter_id, i.glyph, l.unit, l.ordinal AS letter_in_word, l.start, l.stop,
       w.word_id, w.ordinal AS word_in_ayah, w.text AS word, w.spelling,
       v.gid, v.surah, v.ayah, v.page, w.thumn, s.hizb, s.juz
FROM letters l JOIN inventory i USING(cp) JOIN words w USING(word_id)
JOIN verses v USING(gid) JOIN sections s USING(thumn);
CREATE VIEW character_locations AS
SELECT c.pos,c.byte_start,c.cp,i.glyph,i.kind,i.name,c.gid,v.surah,v.ayah,v.page,
       c.pos-v.start AS offset_in_ayah,c.thumn,s.hizb,s.juz,c.word_id,c.letter_id
FROM scalars c JOIN inventory i USING(cp) JOIN verses v USING(gid) JOIN sections s USING(thumn);
