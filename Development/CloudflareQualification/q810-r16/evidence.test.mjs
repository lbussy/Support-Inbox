import assert from "node:assert/strict";
import {measurePair} from "./evidence.mjs";

const marker = "q810.E.probe.worker";
const run = rows => measurePair(rows, marker, () => {}, value => assert.ok(value));
let cases = 0;
for (const order of [false, true]) {
  for (const type of [undefined, "cf-worker-event", "cf-worker-log", "unrecognized"]) {
    for (const placement of [1, 2, 3]) {
      for (const source of ["metadata", "text", "object"]) {
        const rows = [0, 1].map(i => ({
          $metadata: {type, ...(placement & 1 ? {requestId: "same"} : {})},
          $workers: placement & 2 ? {requestId: "same"} : {},
        }));
        const [log, event] = rows;
        if (source === "metadata") log.$metadata.message = marker;
        else log.source = source === "text" ? marker : {message: marker};
        Object.assign(event.$workers, {outcome: "ok", cpuTimeMs: 0, wallTimeMs: 1});
        if (order) rows.reverse();
        assert.deepEqual(run(rows), {cpu: 0, wall: 1});
        for (const bad of [
          {requestId: "different"}, {requestId: null}, {requestId: " same"},
          {cpuTimeMs: 0}, {wallTimeMs: 1}, {outcome: "ok", cpuTimeMs: 1, wallTimeMs: 1},
          {outcome: "ok", cpuTimeMs: 0, wallTimeMs: 2},
        ]) {
          const changed = structuredClone(rows);
          Object.assign(changed[rows.indexOf(log)].$workers, bad);
          assert.throws(() => run(changed), assert.AssertionError);
        }
        cases++;
      }
    }
  }
}
assert.equal(cases, 72);
console.log("PASS 72 telemetry layouts and 504 conflicting or incomplete variants");
