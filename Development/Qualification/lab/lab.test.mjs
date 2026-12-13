import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import { fixture, lab, sha, random } from "./local.mjs";

const small = () => fixture(65536, true);
const file = name => readFileSync(process.env.FIXTURES + "/" + name);
function scenario(name, run, bindings = {}) {
  test(name, { timeout: 30000 }, async () => {
    const l = lab(false, bindings);
    try { await run(l); } finally { await l.close(); }
  });
}
function chunks(data, ms = 0, width = 8192) {
  let offset = 0;
  return new ReadableStream({
    async pull(controller) {
      if (offset >= data.length) return controller.close();
      if (ms) await delay(ms);
      controller.enqueue(data.subarray(offset, offset+width));
      offset += width;
    },
  });
}

scenario("closed validation before provider and authorization", async l => {
  const f = small(), c = l.client(f);
  assert.equal((await c.upload()).status, 403);
  assert.equal((await c.auth({ "X-Lab": "" })).status, 403);
  for (const body of [file("malformed"), Buffer.alloc(16385), Buffer.from("null"),
    Buffer.from(JSON.stringify({ ...JSON.parse(f.receipt), path: "/other" })),
    Buffer.from('{"schema_version":1,' + f.receipt.toString().slice(1))])
    assert.ok([400,413].includes((await c.call("authorize", body)).status));
  for (const n of [26214401,28311552]) assert.equal((await l.client(fixture(n)).auth()).status, 413);
  assert.equal(l.state.github+l.state.calls, 0);
  for (const issue of [{ state:"closed" }, { pull_request:{} }, { locked:true }, { repository_url:"elsewhere" },
    { number:99 }, { labels:[{ name:"no-diagnostics" }] }]) {
    l.state.issue = issue;
    assert.equal((await c.auth()).status,403);
  }
});
scenario("issue-free proof bound to authorization and daily source", async l => {
  const f = fixture("private"), c = l.client(f);
  assert.equal((await c.auth()).status,403);
  assert.equal((await c.auth({ "X-Proof":random() })).status,403);
  assert.equal((await c.auth({ "X-Proof":c.proof() })).status,200);
  assert.equal((await c.auth()).status,200);
  assert.equal((await c.upload()).status,200);
  assert.ok((await c.finish()).complete);
  const other = l.client(fixture("private",true));
  assert.equal((await other.auth({ "X-Proof":c.proof() })).status,403);
  assert.equal((await other.auth({ "X-Proof":other.proof() })).status,429);
  assert.equal(l.state.github,0);
});
scenario("replay and same /64 source contention", async l => {
  const f = small(), c = l.client(f,"B5","2001:db8::1");
  assert.equal((await c.auth()).status,200);
  assert.equal((await c.auth()).status,200);
  assert.equal((await l.client(f).auth()).status,409);
  assert.equal((await l.client(small(),"B5","2001:db8:0:0::2").auth()).status,429);
  assert.equal((await c.finish()).status,409);
  const results = await Promise.all([c.upload(),c.upload()]);
  assert.deepEqual(results.map(r=>r.status).sort(),[200,409]);
  assert.equal((await c.call("finish",small().receipt)).status,422);
  l.state.tamper = { size: 1 };
  assert.equal((await c.finish()).status,422);
  l.state.tamper = {};
  assert.ok((await c.finish()).complete);
  assert.ok((await c.finish()).complete);
  assert.equal((await c.upload()).status,409);
  assert.equal(l.state.files.size,2);
  assert.equal(l.state.github,1);
});
for (const n of [1,2,4,8]) scenario(n + " simultaneous clients with four slots", async l => {
  const clients = Array.from({length:n},(_,i)=>l.client(small(),"B5","192.0.2."+(i+1)));
  const result = await Promise.all(clients.map(async c => {
    const a = await c.auth();
    if (a.status !== 200) return a.status;
    assert.equal((await c.upload()).status,200);
    assert.ok((await c.finish()).complete);
    return 200;
  }));
  assert.equal(result.filter(v=>v===200).length,Math.min(4,n));
  assert.equal(result.filter(v=>v===429).length,Math.max(0,n-4));
});
scenario("direct receipt interruption, replay and metadata recovery",async l=>{
  const f = small(), c = l.client(f,"A2");
  assert.equal((await c.auth()).status,200);
  const links = await c.call("links");
  assert.equal((await l.direct(links.bundle,f.bundle)).status,200);
  assert.equal((await l.direct(links.bundle,f.bundle)).status,403);
  assert.equal((await c.finish()).status,502);
  assert.equal((await l.direct(links.receipt,f.receipt)).status,200);
  assert.ok((await c.finish()).complete);
});
scenario("direct excess bytes reach storage, never verified",async l=>{
  const f=small(), c=l.client(f,"A2");
  await c.auth();
  const links=await c.call("links");
  assert.equal((await l.direct(links.bundle,Buffer.concat([f.bundle,Buffer.from("x")]))).status,200);
  assert.equal((await c.finish()).status,422);
  assert.equal(l.state.files.size,1);
});
for (const v of ["B4","B5"]) scenario(v+" short, trailing bytes, no length and retry budget",async l=>{
  const f=small(), c=l.client(f,v);
  await c.auth();
  assert.equal((await c.upload(chunks(file("truncated")))).status,422);
  assert.equal((await c.upload(chunks(Buffer.concat([f.bundle,Buffer.from("x")])))).status,413);
  assert.equal(l.state.files.size,0);
  assert.equal((await c.upload(chunks(f.bundle))).status,200);
  assert.ok((await c.finish()).complete);
});
scenario("digest mismatch cannot release final byte",async l=>{
  const f=small(), c=l.client(f,"B4");
  await c.auth();
  f.bundle[200]^=1;
  assert.equal((await c.upload()).status,422);
  assert.equal(l.state.files.size,0);
});
scenario("rate limit or upstream refusal and retry volume",async l=>{
  const c=l.client(small());
  await c.auth();
  for (const code of [429,507]) {
    l.state.reject=code;
    assert.ok([429,502].includes((await c.upload()).status));
    assert.equal((await c.finish()).status,409);
  }
  l.state.reject=0;
  assert.equal((await c.upload()).status,429);
  assert.equal(l.state.files.size,0);
},{POLICY:{volume:131072}});
scenario("block list",async l=>assert.equal((await l.client(small()).auth()).status,403),{BLOCKED:[123]});
scenario("global suspension",async l=>assert.equal((await l.client(small()).auth()).status,403),{SUSPEND:"yes"});
scenario("expiry releases concurrency but retains daily debit",async l=>{
  const c=l.client(small());
  assert.equal((await c.auth()).status,200);
  await delay(130);
  assert.equal((await c.upload()).status,403);
  assert.equal((await l.client(small()).auth()).status,429);
},{POLICY:{ttl:100,daily:1}});
scenario("25 MiB minus one and exact with slow sink",async l=>{
  for (const n of [26214399,26214400]) {
    const f=fixture(n), c=l.client(f);
    assert.equal((await c.auth()).status,200);
    let paused=false;
    l.state.pause=async()=>{ if (!paused) { paused=true; await delay(80); } };
    assert.equal((await c.upload()).status,200);
    assert.ok((await c.finish()).complete);
    assert.ok(paused && l.state.maxChunk < n);
  }
});
scenario("paced 8 and 0.5 Mbit/s sources",async l=>{
  for (const ms of [8,131]) {
    const f=small(), c=l.client(f);
    await c.auth();
    assert.equal((await c.upload(chunks(f.bundle,ms))).status,200);
    assert.ok((await c.finish()).complete);
  }
});

test("native stream cancellation, backpressure and invalid length", {timeout:10000},async()=>{
  const {Miniflare,convertV4MiniflareOptions}=await import("miniflare");
  const runtime=new Miniflare(convertV4MiniflareOptions({
    cf:false, host:"127.0.0.1", outboundService:()=>{throw Error("Unexpected egress");},
    modules:["transport.mjs","stream.mjs"].map(path=>({type:"ESModule",path})),compatibilityDate:"2026-01-01",
  }));
  try {
    for(const scenario of ["slow","length","disconnect","timeout","reject","stall-source","stall-sink"]) {
      const r=await (await runtime.dispatchFetch("https://lab.invalid/"+scenario)).json();
      assert.equal(r.accepted,scenario==="slow");
      assert.ok(r.ahead<=5 && r.leadBytes<=5*16384);
      if (scenario==="slow") {
        assert.equal(r.outputBytes,8*1024*1024);
        console.log("Slow sink maximum producer lead (bytes)",r.leadBytes);
      }
      if (scenario.startsWith("stall-")) assert.ok(r.inputBytes<8*1024*1024);
      if(["reject","timeout"].includes(scenario)) assert.ok(r.cancelled && r.produced<10);
      if(scenario==="length") assert.equal(r.consumed,0);
    }
  } finally {await runtime.dispose();}
});
