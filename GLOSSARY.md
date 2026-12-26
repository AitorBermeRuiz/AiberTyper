# Glossary

AiberTyper is typing practice: the user types quotes from a collection and gets a score for each round. Use these names in code, docs and commits.

## Texts

**Collection**:
A named set of quotes in Spanish and English, built in or loaded from a file the user imports.
_Avoid_: pack

**Quote**:
The unit a collection holds and a round picks whole: one or more sentences, typed in a single go. The UI calls it "frase".
_Avoid_: sentence, text, phrase

**Source**:
Who said or wrote a quote and where: author and work. Every quote in a built-in themed collection has one; in the General collection and in user collections it may be missing.
_Avoid_: author, reference

## Practice

**Round**:
One attempt at a text made of quotes: what has been typed, every keystroke and the live score. It is forgotten once it ends; only its round result is kept.
_Avoid_: test, session, game

**Round result**:
A finished round as kept in the history: date, language, WPM, accuracy and seconds.
_Avoid_: score, attempt

**History**:
Every round result, in every language and collection.

**Streak**:
Days in a row with at least one round result, in the user's calendar and time zone, counted back from today; while today has none yet, back from yesterday. The best streak is the longest one in the whole history. The UI calls it "racha".
_Avoid_: run, chain

**Daily goal**:
Three round results in one day, fixed. It only measures today: one round is enough to keep the streak. The UI calls it "objetivo diario" and shows it as `Hoy: 2 de 3`.
_Avoid_: target, quota

**Key stats**:
Hits and misses per key and per pair of keys, what was typed instead, and the time spent on them (totals only), learned from every finished round. The recent keystrokes of a key weigh more than its old ones. Mac only.

**Weak key**, **weak pair**:
A key the user misses more than their keys overall, or a key missed more right after one particular key. Needs enough keystrokes to count.
_Avoid_: bad key, problem key

**Slow key**, **slow pair**:
A key the user takes longer on than on their keys overall, or a key that takes longer right after one particular key than anywhere else. Measured from the time since the keystroke before, leaving out pauses over 2 s. Needs enough timed keystrokes to count.
_Avoid_: hard key, hesitation key

**Tip**:
One Spanish sentence for a weak or slow key or pair: the likely cause and what to do. Weak ones come first. The UI calls it "consejo".
_Avoid_: hint (the footer shows key hints), advice

## Score

**WPM**:
Correct characters typed per minute, divided by five. Mistakes, even corrected ones, add nothing.
_Avoid_: speed

**Accuracy**:
The share of keystrokes that were right, counting mistakes the user later corrected.

**Consistency**:
How even the WPM stayed across one round: 100 % minus the standard deviation of its speed over 2 s windows divided by their mean. Computed from the round in memory and stored nowhere; a round under 3 s has none. Mac only. The UI calls it "regularidad" and shows it as `Regularidad: 82%` over the round's speed curve.
_Avoid_: steadiness, stability

**Recent WPM**:
The average WPM of the last 10 round results in the history, in any language. It sets how long the next round is.
_Avoid_: average, mean

**Ghost**:
A faint mark on the progress bar during a round: where the user would be, from their first keystroke, typing at the recent WPM they had when the round started. It stops at the end of the bar, and there is none while the history is empty. The UI calls it "tu marca" and a switch turns it off.
_Avoid_: pacer, rival

**Record**:
A round result whose WPM beats every earlier round result in the same language. The first round result in a language is never a record.
_Avoid_: best, personal best

**Achievement**:
Something the history earns by a rule: the first round result, 100, 500 and 1000 round results, a round result with no wrong keystroke, a round result at 50, 60, 80 or 100 WPM as the app shows them, a round result in each language, and 7 or 30 days in a row. Nothing is stored: the list comes from the round results, with the date of the round that earned each, so a history copied from another computer brings its achievements. The results screen shows the new ones as `LOGRO: <nombre>`.
_Avoid_: badge (the labels of the results screen are tags), trophy, medal

**Ranking**:
The online list of the best round result of each person in one language and one built-in collection, kept by the ranking server. On the Mac everyone takes part from their first round, under a random `RandomUser-` name until they change it; on Windows only once they type a name. An empty name in Ajustes turns it off. A person is a name plus a random device id, with no account. Only round results with at least 95 % accuracy are sent. The UI calls it "ranking".
_Avoid_: leaderboard (in UI and docs; the code type is `Leaderboard`), scoreboard, classification
