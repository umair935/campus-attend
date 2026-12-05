import assert from "node:assert/strict";
import { test } from "node:test";

import { codeFor, parse, stepAt, verify } from "../src/codes";

test("matches the vector shared with the Dart tests", () => {
  assert.equal(codeFor("test-secret", "session-42", 123456), "bfac1e1e");
  assert.equal(codeFor("test-secret", "session-42", 123457), "b5efaf2a");
});

test("accepts the current and previous step only", () => {
  const now = new Date(Date.UTC(2026, 11, 5, 9, 0, 0));
  const step = stepAt(now);
  const scanned = { classId: "c", sessionId: "s", step, code: codeFor("k", "s", step) };
  assert.equal(verify("k", scanned, now), true);
  assert.equal(verify("k", scanned, new Date(now.getTime() + 15_000)), true);
  assert.equal(verify("k", scanned, new Date(now.getTime() + 30_000)), false);
  assert.equal(verify("wrong", scanned, now), false);
});

test("parses only well-formed codes", () => {
  assert.deepEqual(parse("campusattend:1:c1:s1:42:abcdef12"), { classId: "c1", sessionId: "s1", step: 42, code: "abcdef12" });
  assert.equal(parse("campusattend:1:c1:s1:x:abcdef12"), null);
  assert.equal(parse("https://example.com"), null);
  assert.equal(parse("campusattend:1:c1:s1:42:ABCDEF12"), null);
});
