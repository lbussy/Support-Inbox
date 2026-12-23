import assert from "node:assert/strict";
import {reserveOnce} from "./grants/reservation.mjs";
import {core,ingress,production} from "./isolation.mjs";
import {qualify as qualify8,reconcile,freezeInventory} from "./inventory.mjs";
import {fixture as mock} from "./fixture7.mjs";

const label="Q810R8-1000000000000-S";
assert.equal(reserveOnce(process.cwd(),label.replace("R8","R7")),false);
assert.equal(reserveOnce(process.cwd(),label),true);
assert.throws(()=>reserveOnce(process.cwd(),label),{code:"EEXIST"});

const account="a".repeat(32),start=1797786396000;
function setup(){
 const f=mock(),names=[core,ingress,production];
 const view={account,start,host:ingress+".wsprrypi.workers.dev",issues:{OPEN:"1",PR:"2",CLOSED:"3"},unfiltered:true,settled:true,singlePage:true,reservesVerified:true,
  rows:[core,production],total:null,search:{account,start,query:ingress,complete:true,total:2,rows:[ingress,core]},
  details:names.map(name=>({name,account,start,active100:true,active:f.baseline[name]?.[0]??"deadbeef",
   routes:["off","domain","none"],history:f.baseline[name]?.slice(),off:true,isolated:true,secretsAbsent:true,loggingOff:true}))};
 const stats={lists:0,closed:false,drivers:[]};
 const io={...f.io,account,start,view,receipt:freezeInventory(account,start,view),authorized:()=>true,ready:()=>true,
  payload(name,p,first){
   const spec=f.io.payload(name,p,first);
   for(const b of spec.bindings)if(b.name==="START")b.text=String(start);
   return spec;
  },
  list(path){stats.lists++;return {success:true,errors:[],...f.io.list(path)}},
  drive(p){stats.drivers.push(p);return p},denied:()=>true,accept:()=>true,
  beginClosure(){stats.closed=true}};
 return {f,io,view,stats};
}
for(const damage of [
 v=>v.issues.PR="1",v=>v.host="wrong.invalid",v=>v.search.total=1,v=>v.search=null,v=>v.search.rows=[core],v=>v.search.complete=false,
 v=>v.search.rows.push("other"),v=>v.search.start--,v=>v.search.account="b".repeat(32),
 v=>v.total=2,v=>v.total=4,v=>v.rows.push(production),v=>v.rows.push("unknown"),
 v=>v.account="b".repeat(32),v=>v.start--,v=>v.unfiltered=false,v=>v.settled=false,
 v=>v.singlePage=false,v=>v.reservesVerified=false,v=>v.details.splice(1,1),
 v=>v.details[1].name=core,v=>v.details[1].off=false,v=>v.details[1].loggingOff=false,
 v=>v.details[1].secretsAbsent=false,v=>v.details[1].isolated=false,
 v=>v.details[1].account="c".repeat(32),v=>v.details[1].active="deadbeef",
 v=>v.details[0].history.pop(),v=>v.details[1].history.reverse(),
 v=>v.details[0].history[1]=v.details[0].history[0],v=>v.details[2].active100=false
]){
 const {f,io,view,stats}=setup();damage(view);
 assert.throws(()=>reconcile(account,start,view));
 assert.equal((await qualify8(io)).failure.code,"inventory.freeze");assert.ok(stats.closed);assert.equal(stats.lists,0);assert.equal(f.writes.length,0);
}
{
 const {io,stats}=setup();io.baseline[core].reverse();
 assert.equal((await qualify8(io)).failure.code,"inventory.freeze");assert.ok(stats.closed);assert.equal(stats.lists,0);
}
for(const damage of [
 e=>e.success=false,e=>e.errors=[{}],e=>e.messages=["partial"],e=>e.result_info.truncated=true,
 e=>e.next_page=2,e=>e.result_info.cursors="next",e=>e.result_info.next_cursor="next",
 e=>e.result.pop(),e=>e.result[0].name="other",e=>e.result[0].id=e.result[1].id,
 e=>e.result_info.page=2,e=>e.result_info.total_count=4,e=>e.result_info.count=2,
 e=>e.result_info.total_pages=2,e=>e.result_info.cursors={after:"next"},e=>e.truncated=true
]){
 const {io,f,stats}=setup();
 const original=io.list;
 io.list=p=>{const e=structuredClone(original(p));damage(e);return e};
 const r=await qualify8(io);
 assert.equal(r.failure.step,"baseline");assert.match(r.failure.code,/^inventory\.(envelope|identity)$/);assert.equal(r.closure.untouched,true);
 assert.equal(stats.lists,1);assert.ok(stats.closed);assert.equal(f.writes.length,0);
 assert.deepEqual(stats.drivers,[]);
}
for(const change of [v=>v.details[2].active="cafebabe",v=>v.details[2].routes.reverse(),
 v=>v.total=3,v=>v.search.rows.reverse()]){
 const {io,view,stats}=setup();change(view);
 assert.equal((await qualify8(io)).failure.code,"inventory.freeze");assert.ok(stats.closed);assert.equal(stats.lists,0);
}
{
 const {view}=setup();
 view.details[0].active+="-0000-4000-8000-000000000123";
 assert.equal(reconcile(account,start,view)[core][0],view.details[0].active);
}
for(const [field,value,phase] of [
 ["START","1000000000000","E"],["HOST","wrong.invalid","E"],["OPEN","5","E"],
 ["STOP","5".repeat(64),"E"],["DRIVER","5".repeat(64),"F"],["SEAL","9".repeat(64),"F"]
]){
 const {io,f,stats}=setup(),original=io.payload;
 io.payload=(name,p,first)=>{
  const spec=original(name,p,first);
  for(const b of spec.bindings)if(p===phase&&b.name===field)b.text=value;
  return spec;
 };
 const result=await qualify8(io);
 assert.equal(result.failure.code,"inventory.payload",field);
 assert.ok(stats.closed);
 if(phase==="E"){assert.equal(f.writes.length,0);assert.equal(stats.lists,0)}
 else assert.deepEqual(result.closure.failures,[]);
 assert.deepEqual(stats.drivers,phase==="E"?[]:["E"]);
}
for(const partial of [true,false]){
 const {io,view,stats}=setup();
 if(!partial){view.rows.push(ingress);view.search=null;view.total=3}
 io.receipt=freezeInventory(account,start,view);
 const result=await qualify8(io);
 assert.equal((await qualify8(io)).failure.code,"inventory.freeze");assert.ok(stats.closed);
 assert.deepEqual(result.evidence,["E","F"]);assert.deepEqual(result.closure.failures,[]);
 assert.equal(stats.lists,1);assert.ok(stats.closed);
}
console.log("PASS R8 partial and complete views, identity and history drift, single authoritative list, no writes on mismatch");
