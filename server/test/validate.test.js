import { test } from "node:test";
import assert from "node:assert/strict";
import { validateScore } from "../src/index.js";

const good = {
  device: "3F2504E0-4F89-41D3-9A0C-0305E82C3301",
  name: "Aitor",
  lang: "es",
  collection: "general",
  wpm: 72.4,
  accuracy: 0.97,
};
const check = (patch) => validateScore({ ...good, ...patch });

test("a valid score passes with the trimmed name", () => {
  assert.deepEqual(check({ name: "  Aitor  " }), { ok: true, score: { ...good, name: "Aitor" } });
});

test("body must be an object", () => {
  for (const body of [null, [], "x", 3]) assert.deepEqual(validateScore(body), { error: "body" });
});

test("device is a UUID in any case", () => {
  assert.equal(check({ device: good.device.toLowerCase() }).ok, true);
  for (const device of ["", "not-a-uuid", "3F2504E0-4F89-41D3-9A0C-0305E82C330", "3F2504E04F8941D39A0C0305E82C3301", "G F2504E0-4F89-41D3-9A0C-0305E82C3301", 42, undefined])
    assert.deepEqual(check({ device }), { error: "device" });
});

test("name is 1-24 characters after trim", () => {
  assert.equal(check({ name: "a".repeat(24) }).ok, true);
  assert.equal(check({ name: ` ${"a".repeat(24)} ` }).ok, true);
  assert.equal(check({ name: "ñ".repeat(24) }).ok, true);
  for (const name of ["a".repeat(25), "", "   ", 5, undefined]) assert.deepEqual(check({ name }), { error: "name" });
});

test("name has no control characters", () => {
  for (const name of ["Ai\ntor", "Ai\u0000tor", "Ai\ttor", "Ai\u007ftor", "Ai\u0085tor"]) assert.deepEqual(check({ name }), { error: "name" });
});

test("name has no format characters", () => {
  for (const name of ["\u200b", "Ai\u202etor"]) assert.deepEqual(check({ name }), { error: "name" });
});

test("lang is es or en", () => {
  assert.equal(check({ lang: "en" }).ok, true);
  for (const lang of ["fr", "ES", "", undefined]) assert.deepEqual(check({ lang }), { error: "lang" });
});

test("collection is built-in", () => {
  for (const collection of ["general", "stoic", "programming", "art-of-war", "cinema", "books"]) assert.equal(check({ collection }).ok, true);
  for (const collection of ["file:mine.json", "General", "", undefined]) assert.deepEqual(check({ collection }), { error: "collection" });
});

test("wpm is finite, above 0 and at most 250", () => {
  assert.equal(check({ wpm: 250 }).ok, true);
  for (const wpm of [250.1, 0, -1, NaN, Infinity, -Infinity, "72", null]) assert.deepEqual(check({ wpm }), { error: "wpm" });
});

test("accuracy is finite, between 0.95 and 1", () => {
  assert.equal(check({ accuracy: 0.95 }).ok, true);
  assert.equal(check({ accuracy: 1 }).ok, true);
  for (const accuracy of [0.949, 1.0001, NaN, Infinity, "1", null]) assert.deepEqual(check({ accuracy }), { error: "accuracy" });
});
