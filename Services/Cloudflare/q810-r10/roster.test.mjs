import "./envelope.test.mjs";
import assert from "node:assert/strict";
import {setup} from "./inventory.test.mjs";
import {freezeInventory,qualify,reconcile} from "./inventory.mjs";
import {core,ingress,production,required,pair} from "./isolation.mjs";

const excluded="documentation-nexus",roster=[...required,excluded];
assert.deepEqual(roster,["si-q810-r2-core","si-q810-r2","wsprrypi-support","documentation-nexus"]);
assert.ok(Object.isFrozen(required) && Object.isFrozen(pair));
const permutations = a => a.length ? a.flatMap((x,i) =>
  permutations(a.filter((_,j)=>i!==j)).map(rest=>[x,...rest])) : [[]];
const orderings=permutations([0,1,2,3]);
const full=view=>Object.assign(view,{rows:[...roster],total:4,search:null});
let rejected=0;
for(const change of [
  v=>v.rows.pop(),v=>v.rows.push("other"),v=>v.rows[3]=production,
  v=>v.rows[3]=ingress.toUpperCase(),v=>v.rows[3]=production.toUpperCase(),
  v=>v.rows[3]=excluded+" ",v=>v.total=3,v=>v.total=5,
  v=>v.details.push({...v.details[2],name:excluded}),
  v=>v.details[2].name=excluded,v=>v.details[0].name=excluded,
  v=>v.host=excluded+".wsprrypi.workers.dev",
  v=>v.search={rows:[ingress]},v=>v.rows.splice(1,1)
]){
  const {io,view}=setup();
  full(view);
  change(view);
  assert.throws(()=>freezeInventory(io.account,io.start,view));
  rejected++;
}
for(const change of [
  v=>v.rows.shift(),v=>v.rows[2]=core,
  v=>v.search.query=excluded,v=>v.search.rows[1]=excluded,
  v=>v.search.rows[0]=excluded,v=>v.total=3
]){
  const {io,view}=setup();
  change(view);
  assert.throws(()=>reconcile(io.account,io.start,view));
  rejected++;
}
{
  const {io,view,stats,f}=setup();
  view.rows[2]="other";
  assert.equal((await qualify(io)).failure.code,"inventory.freeze");
  assert.ok(stats.closed && !stats.lists && !f.writes.length);
}
function wire(io,change){
  const list=io.list;
  io.list=path=>{
    const envelope=JSON.parse(list(path).bytes);
    change(envelope.result,envelope.result_info);
    return {status:200,bytes:Buffer.from(JSON.stringify(envelope))};
  };
}
for(const change of [
  rows=>rows.pop(),rows=>rows.push({name:"other",id:"f".repeat(32)}),
  rows=>rows[3].name=production,rows=>rows[3].name=core.toUpperCase(),
  rows=>rows[3].name="",rows=>rows[3].name=excluded+"\u200b",
  rows=>rows[3].id=null,rows=>delete rows[3].id,
  ...[0,1,2].map(i=>rows=>rows[3].id=rows[i].id),
  rows=>rows[0].name=excluded,rows=>rows[1].name=excluded,
  (rows,p)=>{rows.shift();p.count=p.total_count=3},
  (rows,p)=>{rows.push({id:"f".repeat(32),name:excluded});p.count=p.total_count=5}
]){
  const {io,stats,f}=setup();
  wire(io,change);
  let bound=false;
  io.bindInventory=()=>{bound=true;return true};
  const result=await qualify(io);
  assert.equal(result.failure.step,"baseline");
  assert.match(result.failure.code,/^inventory\.(rows|identity|names|count)$/);
  assert.ok(stats.closed && stats.lists===1 && result.closure.untouched);
  assert.ok(!bound && !stats.drivers.length && !f.writes.length);
  rejected++;
}
for(const order of orderings){
  const {io,view,f,stats}=setup();
  full(view);
  view.rows=order.map(i=>roster[i]);
  io.receipt=freezeInventory(io.account,io.start,view);
  assert.deepEqual(Object.keys(io.receipt.pins),pair);
  const docs=f.workers[3],original=structuredClone(docs);
  wire(io,(rows,p)=>{
    const sorted=order.map(i=>rows[i]).reverse();
    rows.splice(0,4,...sorted);
    p.per_page=4;
  });
  let bound=false;
  io.bindInventory=ids=>{
    assert.deepEqual(ids,{[core]:f.workers[0].id,[ingress]:f.workers[1].id});
    assert.ok(!bound && Object.isFrozen(ids));
    return bound=true;
  };
  for(const key of ["read","write","payload","record"]){
    const originalCall=io[key];
    io[key]=(...args)=>{
      const target=args[0];
      for(const row of [f.workers[2],docs]) {
        assert.ok(!target.includes(row.id) && !target.includes(row.name));
      }
      return originalCall(...args);
    };
  }
  const result=await qualify(io);
  assert.deepEqual(result.evidence,["E","F"]);
  assert.ok(bound && stats.closed && stats.lists===1);
  assert.deepEqual(result.closure.failures,[]);
  assert.deepEqual(docs,original);
}
{
  const {io,f,stats}=setup();
  f.workers[0].references.workers.push(f.workers[3]);
  const result=await qualify(io);
  assert.equal(result.failure.code,"caller.count");
  assert.ok(!f.writes.length && !stats.drivers.length && stats.closed);
}
console.log("PASS R10",orderings.length,"orders,",rejected,"invalid rosters, receipt drift and excluded caller");
for(const phase of ["E","F"]){
  const {io,f,stats}=setup();
  const payload=io.payload;
  io.payload=(name,p,first)=>{
    const spec=payload(name,p,first);
    if(p===phase && name===ingress)
      spec.bindings.find(b=>b.name==="CORE").service=excluded;
    return spec;
  };
  const result=await qualify(io);
  assert.equal(result.failure.code,"inventory.payload");
  assert.deepEqual(stats.drivers,phase==="E"?[]:["E"]);
  assert.ok(stats.closed);
  if(phase==="E") assert.ok(!stats.lists && !f.writes.length);
  else assert.deepEqual(result.closure.failures,[]);
}
{
  const {io,f,stats}=setup();
  const row=f.workers[3];
  f.workers[0].references.workers=[{name:row.name,id:row.id}];
  assert.equal((await qualify(io)).failure.code,"caller.id");
  assert.ok(!f.writes.length && !stats.drivers.length && stats.closed);
}
{
  const {io,f,stats}=setup();
  wire(io,rows=>{rows[3].created_on="unrelated";rows[0].created_on="unrelated"});
  const result=await qualify(io);
  assert.equal(result.failure.code,"inventory.creation");
  assert.ok(!f.writes.length && !stats.drivers.length && stats.closed);
}
console.log("PASS R10 excluded binding and caller substitution, target creation checks");
// Independent complete observations, including unrelated churn and Pages-only rows.
const extras=n=>Array.from({length:n-3},(_,i)=>({name:i?"other-"+i:excluded,id:String(i+1).repeat(32)}));
function resize(rows,p,n) {
  rows.splice(3,rows.length-3,...extras(n));
  p.count=p.total_count=n;
  p.per_page=10;
}
for(let c=3;c<=10;c++) for(let e=3;e<=10;e++){
  const {io,view,stats}=setup();
  full(view);
  view.rows=[...required,...extras(c).map(r=>r.name)];
  view.total=c;
  if(c===e && c>3) view.rows[3]="pages-only";
  io.receipt=freezeInventory(io.account,io.start,view);
  wire(io,(rows,p)=>resize(rows,p,e));
  const result=await qualify(io);
  assert.deepEqual(result.evidence,["E","F"]);
  assert.deepEqual(result.closure.failures,[]);
  assert.ok(stats.closed && stats.lists===1);
}
for(const missing of [true,false]){
  const {io,view}=setup();
  if(!missing) full(view);
  view.rows=[...required.filter(x=>!missing||x!==ingress),...extras(10).map(r=>r.name)];
  view.total=10;
  assert.doesNotThrow(()=>reconcile(io.account,io.start,view));
  view.rows.push("eleventh");
  view.total=null;
  assert.throws(()=>reconcile(io.account,io.start,view));
}
for (const damage of [
  (rows,p)=>resize(rows,p,11),
  (rows,p)=>{resize(rows,p,10);p.per_page=9},
  (rows,p)=>{resize(rows,p,10);rows[9].id=rows[8].id},
  (rows,p)=>{resize(rows,p,10);rows[9].name=rows[8].name.toUpperCase()},
  (rows,p)=>{resize(rows,p,10);rows[9].name=core},
  (rows,p)=>{resize(rows,p,10);rows[0].name=core+"-preview"},
  (rows,p)=>{resize(rows,p,10);rows[2].name="other-prod"}
]){
  const {io,stats,f}=setup();
  wire(io,damage);
  const result=await qualify(io);
  assert.equal(result.failure.step,"baseline");
  assert.ok(stats.closed && !f.writes.length && !stats.drivers.length && stats.lists===1);
}
console.log("PASS 64 combinations of independent inventory sizes, missing labels, duplicate rows and overflow");
{
  const {io,view}=setup();
  const sibling=ingress+"-unrelated";
  view.rows.push(sibling);
  view.search.rows.push(sibling);
  view.search.total=3;
  assert.doesNotThrow(()=>reconcile(io.account,io.start,view));
  view.search.rows.shift();
  view.search.total=2;
  assert.throws(()=>reconcile(io.account,io.start,view));
}
for(const field of ["domains","routes"]){
  const {io,f,stats}=setup();
  f.workers[1].references[field]=[{name:"unexpected.invalid"}];
  const result=await qualify(io);
  assert.equal(result.failure.code,"references.external");
  assert.ok(!f.writes.length && !stats.drivers.length && stats.closed);
}
console.log("PASS unrelated search match is never ingress, direct domains and routes block reuse");
