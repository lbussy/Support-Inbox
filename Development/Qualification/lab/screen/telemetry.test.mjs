// Offline adaptation of the B4 screen. No provider client or deployment authority.
import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";

const [canary, full] = JSON.parse(readFileSync(new URL("observations.json", import.meta.url)));

function screen(events) {
  const counts = { authorize: 1, upload: 1, finish: 1, ledger: 4, sink: 2 };
  const violations = [];
  for (const { op, cpu, wall, matched, http, ok } of events) {
    assert(Object.hasOwn(counts, op) && --counts[op] >= 0);
    assert(ok === true && Number.isFinite(cpu) && cpu >= 0 && Number.isFinite(wall) && wall >= 0);
    if (op === "ledger") continue;
    assert.equal(http, 200);
    if (op !== "sink") assert.equal(matched, true);
    if (cpu >= 10) violations.push([op, cpu]);
  }
  assert(Object.values(counts).every(n => n === 0));
  return violations;
}

test("historical windows retain independent CPU charges", () => {
  assert.deepEqual(screen(canary), []);
  assert.deepEqual(screen(full).sort(), [["sink", 124], ["upload", 234]]);
  assert.equal(full.find(x => x.op === "upload").wall, 658);
});

test("incomplete, unattributed, invalid and threshold readings fail closed", () => {
  assert.throws(() => screen(canary.slice(1)));
  const alter = change => canary.map(x => x.op === "upload" ? {...x, ...change} : x);
  for (const patch of [{matched:false}, {cpu:null}, {wall:-1}, {ok:false}, {http:500}]) {
    assert.throws(() => screen(alter(patch)));
  }
  assert.deepEqual(screen(alter({cpu:10})), [["upload", 10]]);
});
