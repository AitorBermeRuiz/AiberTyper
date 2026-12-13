// The Worker's fetch handler against real SQLite (node:sqlite) with the repo's schema.sql and a fake rate limiter.
import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import path from "node:path";

const server = path.resolve(import.meta.dirname, "..");
const worker = (await import(path.join(server, "src/index.js"))).default;

function makeEnv(limit = Infinity) {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(path.join(server, "schema.sql"), "utf8"));
  const stmt = (sql, args = []) => ({
    bind: (...a) => stmt(sql, a),
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    first: async () => db.prepare(sql).get(...args) ?? null,
    run: async () => db.prepare(sql).run(...args),
  });
  const counts = new Map();
  const keys = [];
  return {
    db, keys,
    DB: {
      prepare: (sql) => stmt(sql),
      batch: async (stmts) => { db.exec("BEGIN"); try { for (const s of stmts) await s.run(); db.exec("COMMIT"); } catch (e) { db.exec("ROLLBACK"); throw e; } },
    },
    LIMITER: { limit: async ({ key }) => { keys.push(key); const n = (counts.get(key) ?? 0) + 1; counts.set(key, n); return { success: n <= limit }; } },
  };
}
const dump = (env) => createHash("sha256").update(JSON.stringify(env.db.prepare("SELECT * FROM scores ORDER BY device, lang, collection").all())).digest("hex");
const post = (env, body, ip = "1.2.3.4") => worker.fetch(new Request("http://x/scores", { method: "POST", headers: { "CF-Connecting-IP": ip }, body: typeof body === "string" ? body : JSON.stringify(body) }), env);
const get = (env, qs) => worker.fetch(new Request(`http://x/scores?${qs}`), env);
const D1 = "3f2504e0-4f89-41d3-9a0c-0305e82c3301", D2 = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
const score = (p = {}) => ({ device: D1, name: "Aitor", lang: "es", collection: "general", wpm: 50, accuracy: 0.97, ...p });

test("S1 L3: valid POST stores, 200 {ok:true}", async () => {
  const env = makeEnv();
  const r = await post(env, score());
  assert.equal(r.status, 200); assert.deepEqual(await r.json(), { ok: true });
  const row = env.db.prepare("SELECT * FROM scores").get();
  assert.equal(row.name, "Aitor"); assert.equal(row.wpm, 50); assert.match(row.date, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/);
});

test("S1 L3: invalid POSTs → 400 {error:field}, nothing stored (byte-identical)", async () => {
  const env = makeEnv();
  await post(env, score());
  const before = dump(env);
  const cases = [
    ["not json", "body"], ["", "body"], ["null", "body"], ["[]", "body"], ['"x"', "body"],
    [JSON.stringify({ ...score(), device: "x' OR 1=1--" }), "device"],
    [JSON.stringify(score({ name: "a".repeat(5_000_000) })), "name"],
    [JSON.stringify(score({ name: "\u0000" })), "name"],
    [JSON.stringify(score({ name: { toString: 1 } })), "name"],
    [JSON.stringify(score({ lang: ["es"] })), "lang"],
    [JSON.stringify(score({ collection: "file:x.json" })), "collection"],
    [JSON.stringify(score({ wpm: 1e309 })), "wpm"], // JSON 1e309 parses to Infinity
    ['{"device":"' + D1 + '","name":"A","lang":"es","collection":"general","wpm":1e309,"accuracy":1}', "wpm"],
    [JSON.stringify(score({ wpm: 251 })), "wpm"],
    [JSON.stringify(score({ accuracy: 0.9 })), "accuracy"],
    ['{"__proto__":{"device":"' + D1 + '"},"name":"A","lang":"es","collection":"general","wpm":50,"accuracy":1}', "device"],
  ];
  for (const [body, field] of cases) {
    const r = await post(env, body);
    assert.equal(r.status, 400, body.slice(0, 60)); assert.deepEqual(await r.json(), { error: field }, body.slice(0, 60));
  }
  assert.equal(dump(env), before);
});

test("S1 L3: SQL in values is stored literally", async () => {
  const env = makeEnv();
  const r = await post(env, score({ name: "'); DROP TABLE scores;--" }));
  assert.equal(r.status, 200);
  assert.equal(env.db.prepare("SELECT name FROM scores").get().name, "'); DROP TABLE scores;--");
  const g = await get(env, `lang=es&collection=general&device=${encodeURIComponent("' OR 1=1 --")}`);
  const j = await g.json(); assert.equal(j.top[0].mine, false); assert.equal(j.me, null);
});

test("S4 L3: keeps the best wpm; accuracy/date replaced only when greater; name on every row of the device", async () => {
  const env = makeEnv();
  await post(env, score({ wpm: 50, accuracy: 0.96 }));
  await post(env, score({ collection: "stoic", wpm: 30 }));
  const d0 = env.db.prepare("SELECT date FROM scores WHERE collection='general'").get().date;
  await new Promise((r) => setTimeout(r, 5));
  await post(env, score({ wpm: 40, accuracy: 1, name: "Nuevo" }));
  let row = env.db.prepare("SELECT * FROM scores WHERE collection='general'").get();
  assert.deepEqual([row.wpm, row.accuracy, row.date, row.name], [50, 0.96, d0, "Nuevo"]);
  assert.equal(env.db.prepare("SELECT name FROM scores WHERE collection='stoic'").get().name, "Nuevo");
  await post(env, score({ wpm: 50, accuracy: 1 })); // equal is not greater
  row = env.db.prepare("SELECT * FROM scores WHERE collection='general'").get();
  assert.deepEqual([row.wpm, row.accuracy, row.date], [50, 0.96, d0]);
  await post(env, score({ wpm: 60, accuracy: 0.95 }));
  row = env.db.prepare("SELECT * FROM scores WHERE collection='general'").get();
  assert.deepEqual([row.wpm, row.accuracy], [60, 0.95]); assert.notEqual(row.date, d0);
  assert.equal(env.db.prepare("SELECT COUNT(*) AS n FROM scores").get().n, 2);
});

test("S5 L3: GET top 20 by wpm desc, ties by earlier date, me outside top, no device ids", async () => {
  const env = makeEnv();
  for (let i = 0; i < 25; i++) {
    const dev = `00000000-0000-0000-0000-${String(i).padStart(12, "0")}`;
    env.db.prepare("INSERT INTO scores VALUES (?,?,?,?,?,?,?)").run(dev, `p${i}`, "es", "general", 100 - (i >> 1), 0.97, `2026-12-13T10:00:${String(59 - i).padStart(2, "0")}.000Z`);
  }
  env.db.prepare("INSERT INTO scores VALUES (?,?,?,?,?,?,?)").run(D2, "other", "en", "general", 200, 1, "2026-12-13T10:00:00.000Z");
  const dev24 = "00000000-0000-0000-0000-000000000024";
  let j = await (await get(env, `lang=es&collection=general&device=${dev24}`)).json();
  assert.equal(j.top.length, 20);
  assert.deepEqual(j.top.slice(0, 3).map((r) => r.name), ["p1", "p0", "p3"]); // same wpm, earlier date first
  assert.deepEqual(j.top.map((r) => r.rank), [...Array(20).keys()].map((i) => i + 1));
  assert.ok(j.top.every((r) => r.mine === false));
  assert.deepEqual(j.me, { rank: 25, name: "p24", wpm: 88, accuracy: 0.97, date: "2026-12-13T10:00:35.000Z", mine: true });
  const dev5 = "00000000-0000-0000-0000-000000000005";
  const raw = await (await get(env, `lang=es&collection=general&device=${dev5}`)).text();
  j = JSON.parse(raw); assert.equal(j.me, null); assert.equal(j.top.filter((r) => r.mine).length, 1);
  assert.ok(!/0000-0000-0000|"device"/.test(raw), "no device id in the response");
  for (const r of j.top) assert.deepEqual(Object.keys(r), ["rank", "name", "wpm", "accuracy", "date", "mine"]);
  assert.equal((await (await get(env, "lang=en&collection=general")).json()).top[0].name, "other");
  assert.deepEqual(await (await get(env, "lang=en&collection=stoic")).json(), { top: [], me: null });
});

test("S1 L3: GET invalid lang/collection → 400", async () => {
  const env = makeEnv();
  for (const [qs, field] of [["collection=general", "lang"], ["lang=fr&collection=general", "lang"], ["lang=es' OR 1=1--&collection=general", "lang"], ["lang=es", "collection"], ["lang=es&collection=file:x.json", "collection"]]) {
    const r = await get(env, qs); assert.equal(r.status, 400, qs); assert.deepEqual(await r.json(), { error: field }, qs);
  }
});

test("S1 L3: any other path or method → 404", async () => {
  const env = makeEnv();
  for (const [m, p] of [["GET", "/"], ["GET", "/scores/"], ["POST", "/score"], ["PUT", "/scores"], ["DELETE", "/scores"], ["PATCH", "/scores"], ["GET", "/leaderboard?lang=es"]]) {
    const r = await worker.fetch(new Request(`http://x${p}`, { method: m }), env); assert.equal(r.status, 404, `${m} ${p}`);
  }
});

test("S1 L3: more than 30 POSTs a minute from one IP → 429, nothing stored; keyed by CF-Connecting-IP", async () => {
  const env = makeEnv(30);
  for (let i = 0; i < 30; i++) assert.equal((await post(env, score({ wpm: 10 + i }))).status, 200);
  const before = dump(env);
  const r = await post(env, score({ wpm: 200 }));
  assert.equal(r.status, 429); assert.deepEqual(await r.json(), { error: "rate" });
  assert.equal(dump(env), before);
  assert.equal((await post(env, score({ wpm: 200 }), "5.6.7.8")).status, 200);
  assert.ok(env.keys.every((k) => k === "1.2.3.4" || k === "5.6.7.8"));
});

test("R1-003: a POST with the same name rewrites no other row", async () => {
  const env = makeEnv();
  await post(env, score());
  await post(env, score({ collection: "stoic" }));
  await post(env, score({ wpm: 10 })); // the name UPDATE is the batch's last statement
  assert.equal(env.db.prepare("SELECT changes() AS n").get().n, 0);
  await post(env, score({ wpm: 10, name: "Otro" }));
  assert.equal(env.db.prepare("SELECT changes() AS n").get().n, 2);
});
