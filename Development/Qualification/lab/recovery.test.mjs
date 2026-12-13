import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync, mkdtempSync} from "node:fs";
import {setTimeout as delay} from "node:timers/promises";
import {fixture, lab, random, sha, dropHash} from "./local.mjs";

const file = name => readFileSync(process.env.FIXTURES + "/" + name);
const small = () => fixture(65536,true);
function scenario(name, fn, env={}) {
  test(name,{timeout:15000},async()=>{
    const l = lab(false,env);
    try { await fn(l); } finally { await l.close(); }
  });
}

for (const kind of ["receipt","browser"]) scenario(kind+" v1 wire bytes survive transfer",async l=>{
  const f=fixture(65536);
  f.receipt=file("65536/"+kind);
  const c=l.client(f);
  assert.equal((await c.auth()).status,200);
  assert.equal((await c.upload()).status,200);
  assert.ok((await c.finish()).complete);
  assert.ok([...l.state.files.values()].some(v=>v.data.equals(f.receipt)));
  assert.equal((await c.call("finish",small().receipt)).status,422);
  assert.equal((await c.call("status")).complete,true);
  assert.equal((await l.client(f).call("status")).status,403);
});
scenario("flat receipt validation, byte limit, and duplicate decoded names",async l=>{
  const f=small(), c=l.client(f), t=f.receipt.toString(), r=JSON.parse(t);
  for(const b of [t.replace('"schema_version":1','"schema_version":1.0'),
    '{"case_\\u0069d":"other",'+t.slice(1), file("oversize-receipt"),Buffer.from([255]),
    ...[{created_at_utc:"2026-02-30T00:00:00Z"},{issue_url:"https://example.invalid"},
        {encrypted_size:"65536"},{archive_filename:"../test.tar.gz"},{archive_filename:null},
        {encrypted_sha256:[]},{case_id:undefined},{project_id:"foreign"}].map(x=>JSON.stringify({...r,...x}))])
    assert.ok([400,413].includes((await c.call("authorize",b)).status));
  assert.equal(l.state.calls+l.state.github,0);
  f.receipt=Buffer.from(t.padEnd(16384));
  assert.equal((await c.auth()).status,200);
});
scenario("single use proof, wrong hostname, age, action and source",async l=>{
  const f=fixture("private"),c=l.client(f);
  for(const challenge of [{hostname:"other"},{action:"wrong"},{challenge_ts:"2001-01-01T00:00:00Z"}]){
    l.state.challenge=challenge;
    const a=l.client(f);
    assert.equal((await a.auth({"X-Proof":a.proof()})).status,403);
  }
  l.state.challenge={};
  assert.equal((await c.auth({"X-Proof":c.proof()})).status,200);
  assert.equal((await c.call("status",undefined,{"CF-Connecting-IP":"192.0.2.2"})).status,403);
  assert.equal((await c.auth({"X-Variant":"B4"})).status,403);
});
scenario("bounded enumeration and fail-closed GitHub errors",async l=>{
  for(const code of [301,404,429,503]) {
    l.state.outage=code;
    assert.ok([429,502].includes((await l.client(small()).auth()).status));
  }
  assert.equal((await l.client(small()).auth()).status,429);
  assert.equal(l.state.github,4);
},{POLICY:{attempts:4}});
scenario("terminal status polling budget and operation binding",async l=>{
  const c=l.client(small());
  await c.auth();
  assert.equal((await c.call("links")).status,409);
  assert.equal((await c.auth({"X-Content-Hash":random()})).status,409);
  for(let i=0;i<12;i++) assert.equal((await c.call("status")).status,200);
  assert.equal((await c.call("status")).status,429);
});
for(const v of ["B4","B5"]) {
  scenario(v+" untrusted age, corrupt ciphertext, and blocked promotion",async l=>{
    const f=fixture(65536), c=l.client(f,v);
    await c.auth();
    for(const name of ["invalid-age","corrupt"]) {
      assert.equal((await c.upload(file(name))).status,422);
      assert.equal((await c.finish()).status,409);
    }
    assert.equal(l.state.files.size,v==="B4"?0:1);
    assert.equal((await c.call("status")).complete,false);
  });
  scenario(v+" lost commit response, missing receipt and duplicate completion",async l=>{
    const f=small(), c=l.client(f,v);
    await c.auth();
    l.state.lost=true;
    assert.equal((await c.upload()).status,502);
    assert.equal(l.state.files.size,1);
    l.state.lost=false;
    assert.ok((await c.upload()).recovered);
    for(const k of ["case_id","artifact_id","encrypted_size","encrypted_sha256"])
      assert.equal((await c.call("finish",file("wrong-"+k))).status,422);
    l.state.lostReceipt=true;
    const results=await Promise.all([c.finish(),c.finish()]);
    assert.ok(results.some(r=>r.complete));
    assert.ok(results.every(r=>r.complete||r.status===409));
    assert.equal(l.state.files.size,2);
  });
  scenario(v+" partial destination session never named on bad input",async l=>{
    const f=fixture(65536), c=l.client(f,v);
    await c.auth();
    const body=new ReadableStream({start(s){s.enqueue(f.bundle);s.enqueue(Buffer.from("!"));s.close();}});
    assert.equal((await c.upload(body)).status,413);
    assert.equal(l.state.files.size,0);
    for(const bytes of l.state.sessions.values()) assert.ok(bytes.length<f.bundle.length);
    assert.equal((await c.finish()).status,409);
  });
  for(const fault of ["early","mid","pause"]) scenario(v+" provider "+fault,async l=>{
    const c=l.client(small(),v);
    await c.auth();
    l.state[fault]=fault==="pause"?()=>delay(350):true;
    assert.ok([409,429,502].includes((await c.upload()).status));
    assert.equal(l.state.files.size,0);
    assert.equal((await c.call("status")).complete,false);
  },{POLICY:{lockMs:150}});
}
scenario("direct links expire independently and cannot be redirected",async l=>{
  const f=small(), c=l.client(f,"A2");
  await c.auth();
  const links=await c.call("links");
  l.state.expiries.set(links.bundle,0);
  assert.equal((await l.direct(links.bundle,f.bundle)).status,403);
  assert.equal((await l.direct("https://example.invalid/",f.bundle)).status,403);
  assert.equal((await c.finish()).status,502);
});
for(const count of [1,2,4,8]) for(const race of ["independent","source","global"]) {
  scenario(count+" "+race+" clients",async l=>{
    const clients=Array.from({length:count},(_,i)=>l.client(small(),"B4","192.0.2."+(race==="source"?1:i+1)));
    const results=await Promise.all(clients.map(async c=>{
      const a=await c.auth();
      if(a.status!==200) return a.status;
      assert.equal((await c.upload()).status,200);
      assert.ok((await c.finish()).complete);
      return 200;
    }));
    const allowed=race==="independent"?count:race==="source"?1:Math.min(2,count);
    assert.equal(results.filter(x=>x===200).length,allowed);
    assert.equal(results.filter(x=>x===429).length,count-allowed);
  },{POLICY:{issue:8,daily:race==="global"?2:20}});
}
test("persistent ledger survives workerd restart and suspension",async()=>{
  const root=mkdtempSync(process.env.TMPDIR+"/ledger-");
  const SALT=random(), f=small();
  for(const phase of ["reserve","suspend","resume"]) {
    const l=lab(false,{SALT,SUSPEND:phase==="suspend"?"yes":"no"},root);
    try {
      const c=l.client(f,"B4");
      if(phase==="reserve"){
        assert.equal((await c.auth()).status,200);
        f.recoveryToken=c.token;
      } else if(phase==="suspend") assert.equal((await c.upload()).status,403);
      else {
        assert.equal((await c.upload()).status,200);
        assert.ok((await c.finish()).complete);
      }
    } finally {await l.close();}
  }
});

scenario("one-use challenge cannot move to another receipt or transfer path",async l=>{
  const f=fixture("private"), c=l.client(f);
  const proof=c.proof();
  f.receipt=Buffer.concat([f.receipt,Buffer.from(" ")]);
  assert.equal((await c.auth({"X-Proof":proof})).status,403);
  const d=l.client({...f,recoveryToken:c.token},"B4");
  assert.equal((await d.auth({"X-Proof":c.proof()})).status,403);
});
scenario("default rolling source quota survives completed jobs",async l=>{
  for(let i=0;i<3;i++){
    const c=l.client(small());
    assert.equal((await c.auth()).status,200);
    assert.equal((await c.upload()).status,200);
    assert.ok((await c.finish()).complete);
  }
  assert.equal((await l.client(small()).auth()).status,429);
});
scenario("expired unused issue reservation becomes available",async l=>{
  const a=l.client(small());
  assert.equal((await a.auth()).status,200);
  const b=l.client(small(),"B5","192.0.2.2");
  assert.equal((await b.auth()).status,429);
  await delay(200);
  assert.equal((await b.auth()).status,200);
  assert.equal((await a.upload()).status,403);
},{POLICY:{ttl:150,issue:1}});
scenario("authorization expires while provider is paused",async l=>{
  const c=l.client(small());
  assert.equal((await c.auth()).status,200);
  l.state.pause=()=>delay(350);
  assert.equal((await c.upload()).status,403);
  assert.equal(l.state.files.size,0);
},{POLICY:{ttl:150}});
scenario("malformed labels, disabled baselines and malformed routes",async l=>{
  const c=l.client(small());
  l.state.issue={labels:[{}]};
  assert.equal((await c.auth()).status,403);
  assert.equal((await c.auth({"X-Variant":"B1"})).status,403);
  assert.equal((await c.call("status?x=1")).status,404);
},{BASELINES:"no"});
scenario("B4 with false ordinary digest cannot finish",async l=>{
  const f=fixture(65536);
  f.receipt=file("wrong-encrypted_sha256");
  const c=l.client(f,"B4");
  await c.auth();
  assert.equal((await c.upload()).status,422);
  assert.equal((await c.finish()).status,409);
  assert.equal(l.state.files.size,0);
});

for(const variant of ["B4","B5"]) scenario(variant+" lost third response can reconcile without another transfer",async l=>{
  const c=l.client(small(),variant);
  assert.equal((await c.auth()).status,200);
  assert.equal((await c.call("recover")).status,409);
  l.state.reject=429;
  for(let i=0;i<2;i++) assert.equal((await c.upload()).status,429);
  assert.equal((await c.call("recover")).status,409);
  l.state.reject=0;
  l.state.lost=true;
  assert.equal((await c.upload()).status,502);
  assert.equal((await c.upload()).status,429);
  l.state.lost=false;
  const bytes=l.state.bytes;
  l.state.tamper={content_hash:random()};
  assert.equal((await c.call("recover")).status,422);
  l.state.tamper={};
  assert.ok((await c.call("recover")).recovered);
  assert.equal(l.state.bytes,bytes);
  assert.equal((await c.finish()).verification,variant==="B4"?"sha256-and-metadata":"metadata");
  assert.equal(l.state.files.size,2);
});
scenario("B5 exposes the metadata-only assurance boundary for conflicting client claims",async l=>{
  const f=fixture(65536);
  f.receipt=file("wrong-encrypted_sha256");
  const c=l.client(f,"B5");
  assert.equal((await c.auth()).status,200);
  assert.ok((await c.upload()).staged);
  assert.equal((await c.finish()).verification,"metadata");
  assert.equal((await c.call("status")).verification,"metadata");
});
