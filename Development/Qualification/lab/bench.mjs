import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fixture, lab, sha, dropHash } from "./local.mjs";

const sizes = [65536, 1048576, 5242880, 10485760, 26214400];
const samples = 5;
import {readFileSync} from "node:fs";
const manifest=JSON.parse(readFileSync(process.env.FIXTURES+"/manifest.json"));
let unavailable=false;
function rss() {
  if (unavailable) return null;
  try {
  const rows = execFileSync("ps", ["-axo","ppid=,rss=,comm="], {encoding:"utf8"}).trim().split("\n");
  return rows.map(r => r.trim().split(/\s+/)).filter(([parent,,name]) =>
    +parent === process.pid && name.endsWith("workerd")).reduce((s,r) => s + Number(r[1]),0) || null;
  } catch (err) {
    if(err.code!=="EPERM") throw err;
    unavailable=true;
    console.error("ps unavailable (EPERM), workerd RSS unavailable");
    return null;
  }
}

async function run(variant, size, round) {
  const legacy = variant === "A1";
  const l = lab(legacy);
  const pair = fixture(size);
  const ref = manifest[size];
  assert.equal(pair.bundle.length,size);
  assert.equal(sha(pair.bundle),ref.sha256);
  assert.equal(pair.db,ref.dropbox);
  assert.equal(sha(pair.receipt),ref.receipt_sha256);
  const c = l.client(pair,variant);
  try {
    await l.runtime.ready;
    const rssBefore = rss();
    const cpu = process.cpuUsage(), start = performance.now();
    let outcome = "failed";
    try {
      if (!legacy) assert.equal((await c.auth()).status,200);
      if (legacy || variant === "A2") {
        const links=await c.call(legacy?"v1/issues/123/uploads":"links");
        assert.equal(links.status,200);
        for(const part of ["bundle","receipt"]) {
          const response=await l.direct(links[part],pair[part]);
          assert.equal((await response.json())["content-hash"],dropHash(pair[part]));
        }
      } else assert.equal((await c.upload()).staged,true);
      if(!legacy) assert.equal((await c.finish()).complete,true);
      outcome="accepted";
    } catch (err) { outcome=err.name==="AssertionError"?"failed":"harness-error"; }
    const ms=performance.now()-start, usage=process.cpuUsage(cpu), rssAfter=rss();
    const files=[...l.state.files.values()];
    if(outcome==="accepted") {
      outcome=files.length===2 && ["bundle","receipt"].every(k=>files.some(f=>f.data.equals(pair[k]))) &&
        !l.state.sessions.size && !l.state.links.size ? "verified":"mismatch";
    }
    console.log(JSON.stringify({variant,size,round,outcome,ms,rssBefore,rssAfter,
      nodeUs:usage.user+usage.system,invocations:c.times,dropbox:l.state.calls+(variant.startsWith("A")?2:0),
      github:l.state.github,bytes:l.state.bytes,receipt:pair.receipt.length,sha256:ref.sha256,
      chunks:l.state.chunks,largest:l.state.maxChunk,objects:files.length,sessions:l.state.sessions.size}));
    if(outcome!=="verified") process.exitCode=1;
  } finally {await l.close();}
}
// Rotate variant order. Each observation gets a fresh ledger and identical original bytes.
const variants=["A1","A2","B1","B2","B3","B4","B5"];
for(let round=0;round<samples;round++)
  for(const size of sizes)
    for(let i=0;i<variants.length;i++) await run(variants[(round+i)%variants.length],size,round);
