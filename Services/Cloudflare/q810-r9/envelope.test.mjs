import assert from "node:assert/strict";
import {setup} from "./inventory.test.mjs";
import {qualify} from "./inventory.mjs";
import {validateEnvelope,decodeInventory,readInventory} from "./envelope.mjs";

import {inventory} from "./isolation.mjs";
const marker = "PRIVATE_SENTINEL";
let rejected = 0;
async function run(change, reason, wireOverride) {
  const {io,f,stats} = setup();
  const list = io.list;
  io.list = path => {
    const e = JSON.parse(list(path).bytes);
    Object.assign(e.result_info, {total_pages:1, per_page:10});
    e.messages = [];
    const output = change(e);
    if (wireOverride) return wireOverride.body ? readInventory(wireOverride) : wireOverride;
    const bytes=Buffer.from(JSON.stringify(output === undefined ? e : output));
    return readInventory({status:200,body:[bytes.subarray(0,19),bytes.subarray(19)]});
  };
  let bound = 0;
  io.bindInventory = ids => {
    bound++;
    assert.ok(Object.isFrozen(ids));
    assert.deepEqual(Object.keys(ids).sort(),["si-q810-r2","si-q810-r2-core"]);
    return true;
  };
  const result = await qualify(io);
  assert.equal(bound,reason ? 0 : 1);
  assert.equal(stats.lists,1);
  assert.ok(stats.closed);
  assert.ok(!JSON.stringify(result).includes(marker));
  if (!reason) {
    assert.deepEqual(result.evidence,["E","F"]);
    assert.deepEqual(result.closure.failures,[]);
    return;
  }
  assert.deepEqual(result.failure,{phase:"E",step:"baseline",code:reason},reason);
  assert.equal(result.closure.untouched,true);
  assert.equal(f.writes.length,0);
  assert.deepEqual(stats.drivers,[]);
  rejected++;
}

for (const value of [undefined,[],null]) {
  await run(e=>{
    e.errors=value;
    e.messages=value;
    e.result_info.cursors=null;
    e.cursors={before:null,after:""};
    e.result.reverse();
    const wire=JSON.parse(JSON.stringify(e));
    assert.equal(validateEnvelope(wire),wire);
    const decoded=decodeInventory(200,Buffer.from(JSON.stringify(wire)));
    inventory(decoded.result,decoded.result_info,{
      from:Date.parse("2026-12-20T16:17:12Z"),to:Date.parse("2026-12-20T16:17:34Z")
    });
    return decoded;
  });
}
for (const [key,bad] of Object.entries({
  success:[false,1,"true"], errors:[[marker],false,{}], messages:[[marker],0,""],
  result_info:[null,[]], result:[null,[],{}]
})) for (const value of bad)
  await run(e=>{e[key]=value},"inventory."+({result_info:"info",result:"rows"}[key]||key));
await run(()=>null,"inventory.shape");
await run(e=>{e.result[0].name=e.result[1].name},"inventory.names");
await run(e=>{e.result[0].id=e.result[1].id},"inventory.identity");
for (const [key,bad] of Object.entries({
  page:[null,0,2,"1"],count:[2,4,"3"],total_count:[2,4,null],
  total_pages:[null,0,2,"1"],per_page:[null,2,11,3.5,"10"]
})) for (const value of bad)
  await run(e=>{e.result_info[key]=value},"inventory."+key);
for (const location of ["root","meta"]) {
  for (const [key,value,reason=key] of [
    ["truncated",true],["truncated",null],["cursor",marker],["next",false],
    ["next_page",2],["next_cursor",marker],["cursors",[]],["cursors",{extra:null}],
    ["cursors",{after:marker},"after"],["cursors",{before:1},"before"],
    ["has_more",true,"unknown"],[marker,marker,"unknown"]
  ]) await run(e=>{(location==="root"?e:e.result_info)[key]=value},
    "inventory."+location+"."+reason);
}
await run(()=>{throw Error("inventory.meta.next."+marker)},"unverified");
for(const [status,body,reason] of [
  [206,"{}","http"],[403,marker,"http"],[200,Buffer.alloc(98305),"size"],
  [200,Buffer.from([255]),"json"],[200,"{","json"],
  [200,'{"messages":["PRIVATE_SENTINEL"],"mess\\u0061ges":null}',"duplicate"],
  [200,'{"a":[{"next":2,"next":null}]}',"duplicate"],
  [200,'{"result_info":{"count":3},"result_info":{}}',"duplicate"]
]) await run(()=>{},"inventory."+reason,{status,bytes:Buffer.from(body)});
await run(()=>{},"inventory.http",{success:true,result:[]});
for(const bindInventory of [()=>false,()=>undefined]) {
  const {io,f,stats}=setup();
  const result=await qualify({...io,bindInventory});
  assert.equal(result.failure.code,"inventory.bind");
  assert.ok(stats.closed && result.closure.untouched);
  assert.equal(f.writes.length,0);
  assert.deepEqual(stats.drivers,[]);
}
await run(()=>{},"inventory.stream",{status:200,body:(async function*(){
  yield Buffer.from("{}");
  throw Error(marker);
})()});
let overread=false;
await run(()=>{},"inventory.size",{status:200,body:(async function*(){
  yield Buffer.alloc(98304);
  yield Buffer.alloc(1);
  overread=true;
})()});
assert.equal(overread,false);
await run(()=>{},"inventory.http",{status:206,body:[Buffer.from(marker)]});
assert.equal((await readInventory({status:200,body:[Buffer.alloc(98304)]})).bytes.length,98304);
for (const bad of ["2026-12-20T16:17:34.000000001Z",["2026-12-20T16:17:14Z"],"2026-12-20 16:17:14","2026-12-20T16:17:14"])
  await run(e=>{e.result.find(r=>r.name==="si-q810-r2").created_on=bad},"inventory.creation");
for (const key of ["link","content-range"])
  await run(()=>{},"inventory.headers",{status:200,headers:new Headers({[key]:marker}),body:[]});
await run(()=>{},"inventory.headers",{status:200,redirected:true,body:[]});
for(const number of ["1.00000000000000001","1e0","0.999999999999999999"])
  await run(()=>{},"inventory.page",{status:200,bytes:Buffer.from('{"result_info":{"page":'+number+'}}')});
console.log("PASS R9 empty metadata, complete synthetic E/F, safe baseline rejections:", rejected);

const targets=["si-q810-r2-core","si-q810-r2"];
let mutations=0;
for(const phase of ["E","F","OFF"]) for(const target of targets) for(const damage of [
  spec=>{spec.migrations={}},
  spec=>{spec.attachments=[]},
  spec=>{spec.modules[0].content_type="text/plain"},
  spec=>{spec.modules[0].content_base64+="!"},
  spec=>{spec.modules[0].name="other"},
  spec=>{spec.bindings[0].extra=marker},
  spec=>{spec.bindings.at(-1).type="plain_text"},
  spec=>{spec.bindings.at(-1).extra=marker},
  spec=>{spec.bindings.find(b=>b.name==="PHASE").text="OTHER"}
]) {
  const {io,f,stats}=setup(), payload=io.payload;
  io.payload=(x,p,first)=>{
    const spec=payload(x,p,first);
    if(x===target && p===phase) damage(spec);
    return spec;
  };
  const result=await qualify(io);
  assert.ok(stats.closed && !JSON.stringify(result).includes(marker));
  assert.ok(["inventory.payload","module.digest"].includes(result.failure.code));
  if(phase==="F") {
    assert.deepEqual(stats.drivers,["E"]);
    assert.deepEqual(result.closure.failures,[]);
  } else {
    assert.equal(f.writes.length,0);
    assert.equal(stats.lists,0);
    assert.deepEqual(stats.drivers,[]);
  }
  mutations++;
}
{
  const {io,f,stats}=setup();
  const d=f.history[targets[0]][0];
  d.created_on=[d.created_on];
  const result=await qualify(io);
  assert.equal(result.failure.code,"history.time");
  assert.ok(stats.closed && !f.writes.length);
}
{
  const {io,stats}=setup(), payload=io.payload;
  const calls=new Set();
  io.payload=(x,p,first)=>{
    assert.ok(!calls.has(x+p));
    calls.add(x+p);
    return payload(x,p,first);
  };
  let reads=0;
  io.ready=()=>{throw {get message(){reads++;return marker}}};
  const result=await qualify(io);
  assert.equal(result.failure.code,"unverified");
  assert.equal(reads,0);
  assert.equal(calls.size,4);
  assert.ok(stats.closed);
  assert.deepEqual(result.closure.failures,[]);
}
console.log("PASS R9 staging and shutdown mutations:",mutations,"timestamp coercion, cached shutdown, error redaction");
{
  const {io,view,f,stats}=setup(), payload=io.payload;
  io.payload=(x,p,first)=>{
    const spec=payload(x,p,first);
    if(p==="OFF") view.issues.OPEN="7";
    for(const b of spec.bindings) if(b.name==="OPEN") b.text=view.issues.OPEN;
    return spec;
  };
  const result=await qualify(io);
  assert.equal(result.failure.code,"inventory.payload");
  assert.ok(stats.closed && stats.lists===0 && !f.writes.length);
}
{
  const {io,view}=setup();
  view.issues.EXTRA="8";
  const {freezeInventory}=await import("./inventory.mjs");
  assert.throws(()=>freezeInventory(io.account,io.start,view),/inventory.fixtures/);
}
console.log("PASS immutable issue selection across shutdown preparation");
for(const kind of ["module.digest","history.time"]){
  const {io,f,stats}=setup();
  const d=f.history[targets[0]][0];
  if(kind==="module.digest") f.versions.get(d.versions[0].version_id).modules[0].content_base64+="!";
  else d.created_on="2026-12-20T16:52:39.000001Z";
  const result=await qualify(io);
  assert.equal(result.failure.code,kind);
  assert.ok(stats.closed && !f.writes.length);
}
