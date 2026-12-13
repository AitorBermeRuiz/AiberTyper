const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const LANGS = ["es", "en"];
// The built-in collection ids of the app (`Collection.builtIn`); user collections never rank.
const COLLECTIONS = ["general", "stoic", "programming", "art-of-war", "cinema", "books"];
const TOP = 20;

const isNumber = (v) => typeof v === "number" && Number.isFinite(v);

// Returns { ok: true, score } with the trimmed name, or { error: "<field>" }.
export function validateScore(body) {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return { error: "body" };
  const { device, name, lang, collection, wpm, accuracy } = body;
  if (typeof device !== "string" || !UUID.test(device)) return { error: "device" };
  if (typeof name !== "string") return { error: "name" };
  const trimmed = name.trim();
  const length = [...trimmed].length;
  if (length < 1 || length > 24 || /[\p{Cc}\p{Cf}]/u.test(trimmed)) return { error: "name" };
  if (!LANGS.includes(lang)) return { error: "lang" };
  if (!COLLECTIONS.includes(collection)) return { error: "collection" };
  if (!isNumber(wpm) || wpm <= 0 || wpm > 250) return { error: "wpm" };
  if (!isNumber(accuracy) || accuracy < 0.95 || accuracy > 1) return { error: "accuracy" };
  return { ok: true, score: { device, name: trimmed, lang, collection, wpm, accuracy } };
}

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

async function postScore(request, env) {
  const { success } = await env.LIMITER.limit({ key: request.headers.get("CF-Connecting-IP") ?? "" });
  if (!success) return json({ error: "rate" }, 429);
  let body;
  try {
    body = await request.json();
  } catch {
    return json({ error: "body" }, 400);
  }
  const result = validateScore(body);
  if (result.error) return json(result, 400);
  const s = result.score;
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO scores (device, name, lang, collection, wpm, accuracy, date) VALUES (?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (device, lang, collection) DO UPDATE SET wpm = excluded.wpm, accuracy = excluded.accuracy, date = excluded.date
       WHERE excluded.wpm > scores.wpm`
    ).bind(s.device, s.name, s.lang, s.collection, s.wpm, s.accuracy, new Date().toISOString()),
    env.DB.prepare("UPDATE scores SET name = ? WHERE device = ? AND name <> ?").bind(s.name, s.device, s.name),
  ]);
  return json({ ok: true });
}

async function getScores(url, env) {
  const lang = url.searchParams.get("lang");
  const collection = url.searchParams.get("collection");
  if (!LANGS.includes(lang)) return json({ error: "lang" }, 400);
  if (!COLLECTIONS.includes(collection)) return json({ error: "collection" }, 400);
  const device = url.searchParams.get("device") ?? "";
  const { results } = await env.DB.prepare(
    `SELECT name, wpm, accuracy, date, device = ? AS mine FROM scores
     WHERE lang = ? AND collection = ? ORDER BY wpm DESC, date ASC LIMIT ?`
  ).bind(device, lang, collection, TOP).all();
  const top = results.map((r, i) => ({ rank: i + 1, name: r.name, wpm: r.wpm, accuracy: r.accuracy, date: r.date, mine: r.mine === 1 }));
  let me = null;
  if (device && !top.some((r) => r.mine)) {
    const r = await env.DB.prepare(
      `SELECT s.name, s.wpm, s.accuracy, s.date,
         (SELECT COUNT(*) FROM scores o WHERE o.lang = s.lang AND o.collection = s.collection
            AND (o.wpm > s.wpm OR (o.wpm = s.wpm AND o.date < s.date))) + 1 AS rank
       FROM scores s WHERE s.device = ? AND s.lang = ? AND s.collection = ?`
    ).bind(device, lang, collection).first();
    if (r) me = { rank: r.rank, name: r.name, wpm: r.wpm, accuracy: r.accuracy, date: r.date, mine: true };
  }
  return json({ top, me });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/scores" && request.method === "POST") return postScore(request, env);
    if (url.pathname === "/scores" && request.method === "GET") return getScores(url, env);
    return json({ error: "not found" }, 404);
  },
};
