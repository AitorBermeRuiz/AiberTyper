CREATE TABLE IF NOT EXISTS scores (
  device TEXT NOT NULL,
  name TEXT NOT NULL,
  lang TEXT NOT NULL,
  collection TEXT NOT NULL,
  wpm REAL NOT NULL,
  accuracy REAL NOT NULL,
  date TEXT NOT NULL,
  PRIMARY KEY (device, lang, collection)
);

CREATE INDEX IF NOT EXISTS scores_ranking ON scores (lang, collection, wpm DESC, date);
