import assert from "node:assert/strict";
import {decodeBody} from "./envelope.mjs";
import {verifyGroups} from "./gate.mjs";
import {createHash} from "node:crypto";
import {copyFileSync,mkdtempSync,readFileSync,writeFileSync,readdirSync} from "node:fs";
import {fixture} from "./fixture7.mjs";
import {core,ingress,production} from "./isolation.mjs";
import {freezeInventory as real} from "./inventory.mjs";
import {reserveOnce} from "./grants/reservation.mjs";
const account="a".repeat(32),namespace="c".repeat(32),start=Date.parse("2026-12-20T21:00:00Z");
const pin=x=>createHash("sha256").update(JSON.stringify(x)).digest("hex");
assert.throws(()=>verifyGroups(account,namespace,account),/grant.scope/);
assert.throws(()=>decodeBody(Buffer.from('{"result":{"enabled":true,"enabl\\u0065d":false}}')),/inventory.duplicate/);
assert.throws(()=>decodeBody(Buffer.alloc(98305)),/inventory.size/);
assert.deepEqual(decodeBody(Buffer.from('{"result":{"enabled":false}}')),{result:{enabled:false}});
const sample=fixture().baseline;
const dir=mkdtempSync("./mock-");
assert.equal(reserveOnce(process.cwd()+dir.slice(1),"Q810R11-"+start+"-S"),false);
const charge=()=>reserveOnce(process.cwd()+dir.slice(1),"Q810R12-"+start+"-S");
assert.ok(charge());assert.throws(charge,{code:"EEXIST"});
for(const f of readdirSync(".").filter(f=>f.endsWith(".mjs")))copyFileSync(f,dir+"/"+f);
let code=readFileSync("gate.mjs","utf8");
for(const [key,value] of Object.entries({account,namespace,history:[account,sample[core],sample[ingress]]})){
  code=code.replace(new RegExp(key+'Pin="[a-f0-9]{64}"'),key+'Pin="'+pin(value)+'"');
}
writeFileSync(dir+"/gate.mjs",code);
const {freezeInventory,qualify}=await import(dir+"/inventory.mjs");
function setup(){
 const f=fixture(),v={start,account,reservesVerified:true,reserveDays:["2026-12-20","2026-12-21"],
  issues:{OPEN:"477",CLOSED:"493",PR:"489"},host:ingress+".wsprrypi.workers.dev",
  priorClosure:true,priorEOnly:true,screen:{namespace,worker:core,instance:"Q810-r2",covering:true,requests:4,errors:0,storage:"20.48 kB"},
  production:{name:production,active100:true,active:"deadbeef",routes:["domain","url off","preview off"]}};
 const stats={closed:false,lists:0,drivers:[]};
 const io={...f.io,account,start,view:v,receipt:freezeInventory(account,start,v),
  authorized:()=>true,ready:()=>true,denied:()=>true,accept:()=>true,
  drive(p){stats.drivers.push(p);return p},beginClosure(){stats.closed=true},
  payload(x,p,b){const spec=f.io.payload(x,p,b);for(const k of spec.bindings){
   if(k.name==="START")k.text=String(start);
   if(Object.hasOwn(v.issues,k.name))k.text=v.issues[k.name];
  }return spec},
  list(path){stats.lists++;return {status:200,bytes:Buffer.from(JSON.stringify({success:true,errors:[],...f.io.list(path)}))}},
  bindInventory:()=>true};
 return {v,f,stats,io};
}
assert.throws(()=>real(account,start,setup().v),/inventory.scope/);
let rejected=0;
for(const mutate of [v=>v.screen.namespace=account,v=>v.screen.worker=ingress,v=>v.screen.instance="other",
 v=>v.screen.covering=false,v=>v.screen.requests=0,v=>v.screen.errors++,v=>v.screen.storage="0",
 v=>v.start--,v=>v.account=namespace,v=>v.reserveDays.pop(),v=>v.reservesVerified=false,
 v=>v.production.active100=false,v=>v.production.routes.pop(),v=>v.priorClosure=false,
 v=>v.priorEOnly=false,v=>v.host="other",v=>v.issues.PR="477"]){
 const {v}=setup();mutate(v);assert.throws(()=>freezeInventory(account,start,v));rejected++;
}
async function reject(change,code){
 const {io,f,stats}=setup();change(f,io);
 const r=await qualify(io);
 assert.equal(r.failure?.code,code);
 assert.ok(stats.closed&&r.closure.untouched&&stats.lists<=1);
 assert.equal(f.writes.length,0);assert.deepEqual(stats.drivers,[]);rejected++;
}
for(const x of [core,ingress]){
 for(let i=0;i<sample[x].length;i++){
  await reject(f=>f.history[x][i].versions[0].percentage=99,"history.identity");
  await reject(f=>f.history[x][i].created_on="2026-12-19T00:00:00Z","history.time");
  await reject(f=>f.versions.get(f.history[x][i].versions[0].version_id).modules[0].content_base64="","module.digest");
 }
 await reject(f=>f.history[x].pop(),"history.count");
 await reject(f=>f.history[x][0].versions.push({}),"history.split");
 await reject(f=>{const v=f.history[x][0].versions[0],old=f.versions.get(v.version_id);
  v.version_id="abcdefab"+v.version_id.slice(8);f.versions.set(v.version_id,{...old,id:v.version_id})},"history.pins");
 await reject(f=>f.workers.find(w=>w.name===x).subdomain.enabled=true,"route");
 await reject(f=>f.workers.find(w=>w.name===x).logpush=true,"observability");
 await reject(f=>f.workers.find(w=>w.name===x).references.routes=[{}],"references.external");
}
await reject((f,io)=>io.view.screen.requests++,"inventory.freeze");
await reject((f,io)=>io.bindInventory=()=>false,"inventory.bind");
await reject((f,io)=>io.list=()=>({status:403,bytes:Buffer.from("{}")}),"inventory.http");
await reject((f,io)=>{io.read=p=>{const r=f.io.read(p);if(p.endsWith("/settings"))r.bindings.push({type:"secret_text"});return r}},"bindings.count");
await reject((f,io)=>{io.read=p=>{const r=f.io.read(p);if(p.endsWith("/settings"))r.bindings.find(b=>b.name==="SCREEN").namespace_id=account;return r}},"binding.namespace");
await reject(f=>f.workers.find(w=>w.name===ingress).references.workers=[{name:production}],"caller.count");
await reject(f=>f.workers.find(w=>w.name===core).observability.enabled=true,"observability");
await reject(f=>f.workers.find(w=>w.name===ingress).subdomain.previews_enabled=true,"route");
await reject((f,io)=>{io.read=p=>{const r=f.io.read(p);if(p.endsWith("/settings"))r.bindings.find(b=>b.name==="PHASE").text="E";return r}},"binding.constant");
await reject((f,io)=>{io.read=p=>{const r=f.io.read(p);if(p.endsWith(ingress+"/settings"))r.bindings.find(b=>b.name==="CORE").service=production;return r}},"binding.service");
await reject((f,io)=>{io.list=path=>{const data=f.io.list(path);return {status:200,bytes:Buffer.from(JSON.stringify({success:true,errors:[],...data,next_cursor:"more"}))}}},"inventory.root.next_cursor");
const {io,stats}=setup();
let phase="E";
const counts={E:3,F:0,X:0}; // two verification calls and account subdomain
io.authorized=p=>{phase=p;return true};
io.beginClosure=()=>{phase="X";stats.closed=true};
for(const k of ["read","list","write"]){
 const fn=io[k];io[k]=(...args)=>{counts[phase]++;return fn(...args)};
}
const result=await qualify(io);
assert.equal(result.failure,undefined,JSON.stringify(result.failure));
assert.deepEqual(stats.drivers,["E","F"]);assert.equal(stats.lists,1);assert.ok(stats.closed);
assert.ok(counts.E<=60&&counts.F<=40&&counts.X<=50);
console.log("PASS management calls including grant verification and subdomain",counts);
assert.equal((await qualify(io)).failure.code,"inventory.freeze");
console.log("PASS R12 single inventory, E/F, closure, replay and rejects",rejected);
