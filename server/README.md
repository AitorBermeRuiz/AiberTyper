# AiberTyper ranking server

The online ranking of AiberTyper: a Cloudflare Worker (`src/index.js`, plain JavaScript, no dependencies) with a D1 database (`schema.sql`). There is no login: a device sends a random UUID and a name of its choice. Each device keeps one entry per language and built-in collection, its best round.

## Contract

### `POST /scores`

```json
{"device": "3f2504e0-4f89-41d3-9a0c-0305e82c3301", "name": "Aitor", "lang": "es", "collection": "general", "wpm": 72.4, "accuracy": 0.97}
```

A score is valid when:

- `device` is a UUID (8-4-4-4-12 hex digits, any case);
- `name`, trimmed, is 1–24 characters with no control characters;
- `lang` is `es` or `en`;
- `collection` is a built-in collection: `general`, `stoic`, `programming`, `art-of-war`, `cinema` or `books`;
- `wpm` is a finite number, 0 < wpm ≤ 250;
- `accuracy` is a finite number, 0.95 ≤ accuracy ≤ 1.

Responses (all JSON):

- `200 {"ok": true}`: the entry of that device, language and collection is created, or its `wpm`, `accuracy` and `date` (server time, ISO 8601) are replaced only when the new `wpm` is greater. The name is set on every entry of the device.
- `400 {"error": "<field>"}`: the first invalid field (`body` when the body is not a JSON object). Nothing is stored.
- `429 {"error": "rate"}`: more than 30 requests a minute from one IP (`CF-Connecting-IP`).

### `GET /scores?lang=es&collection=general&device=<uuid>`

`device` is optional. An invalid `lang` or `collection` returns `400 {"error": "<field>"}`.

```json
{"top": [{"rank": 1, "name": "Aitor", "wpm": 72.4, "accuracy": 0.97, "date": "2026-12-13T10:00:00.000Z", "mine": true}], "me": null}
```

`top` is the best 20 by `wpm`, ties going to the earlier date. `mine` marks the entry of `device`. `me` is that entry with its rank when it is outside the top 20, else `null`. Device ids are never returned.

Any other path or method returns `404`.

## Tests

```sh
cd server
node --test
```

They check the validation rules (`validateScore`). To try the Worker locally:

```sh
cd server
npx wrangler d1 execute aibertyper-ranking --local --file=schema.sql
npx wrangler dev --local
curl -X POST localhost:8787/scores -d '{"device":"3f2504e0-4f89-41d3-9a0c-0305e82c3301","name":"Aitor","lang":"es","collection":"general","wpm":72.4,"accuracy":0.97}'
curl 'localhost:8787/scores?lang=es&collection=general'
```

Local data lives in `server/.wrangler/` (ignored by git).

## Deploy

Deployed at `https://aibertyper-ranking.aitorbermeruiz.workers.dev` (the URL in `src/mac/Sources/AiberTyper/Leaderboard.swift`); `wrangler.toml` holds the real D1 id. A redeploy is `npx wrangler deploy`. From scratch on another account:

```sh
cd server
npx wrangler login
npx wrangler d1 create aibertyper-ranking   # paste the printed database_id into wrangler.toml
npx wrangler d1 execute aibertyper-ranking --remote --file=schema.sql
npx wrangler deploy                          # prints the https://aibertyper-ranking.<account>.workers.dev URL
```

A new account has no workers.dev subdomain, and `wrangler deploy` cannot pick one: register it first in the dashboard (Compute → Workers & Pages → Account details → Subdomain). Its TLS certificate takes a few minutes; until then requests fail with a handshake error.

## Deleting an entry by hand

```sh
cd server
npx wrangler d1 execute aibertyper-ranking --remote --command "SELECT device, name, lang, collection, wpm FROM scores ORDER BY wpm DESC LIMIT 50"
npx wrangler d1 execute aibertyper-ranking --remote --command "DELETE FROM scores WHERE device = '<device from the list>'"
```

Never paste a name into a command: names are untrusted and may hold quotes or `$(...)`. Delete by `device`, which the server only accepts as a UUID (hex digits and dashes). That removes every entry of that device; add `AND lang = 'es' AND collection = 'general'` to remove one entry only.
