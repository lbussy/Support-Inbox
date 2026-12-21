import "./roster.test.mjs";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {setup} from "./inventory.test.mjs";
import {qualify} from "./inventory.mjs";
import {core,ingress} from "./isolation.mjs";
let cases=0;
async function reject(change,code){
 const {io,f,stats}=setup();
 change(f,io);
 const result=await qualify(io);
 assert.equal(result.failure.code,code);
 assert.ok(stats.closed && result.closure.untouched);
 assert.equal(f.writes.length,0);
 assert.deepEqual(stats.drivers,[]);
 cases++;
}
for(const target of [core,ingress]){
 for(let i=0;i<(target===core?7:6);i++){
  await reject(f=>{
   const v=f.history[target][i].versions[0].version_id;
   f.versions.get(v).modules[0].content_base64=readFileSync(
    target===core && i<2?"previous.mjs":"r10.mjs"
   ).toString("base64");
  },"module.digest");
  await reject(f=>{f.history[target][i].created_on="2026-12-20T18:00:00Z"},"history.time");
  await reject(f=>{f.history[target][i].versions[0].percentage=99},"history.identity");
 }
 await reject(f=>{f.history[target].splice(0,2)},"history.count");
 await reject(f=>{
  const newest=f.history[target][0].versions[0].version_id;
  f.versions.get(newest).modules[0].content_base64=readFileSync("candidate.mjs").toString("base64");
 },"module.digest");
}
for(const n of [2,3,5,"4"])await reject((f,io)=>{io.baseline.priorRequests=n},"recovery.evidence");
console.log("PASS R11 history, generation swaps, allocation and predecessor count rejects",cases);
for(const gate of ["E","F"]){
 for(const throws of [false,true]){
  const {io,stats}=setup();
  io.denied=p=>{
   if(p!==gate)return true;
   if(throws)throw Error("private failure");
   return false;
  };
  const result=await qualify(io);
  assert.equal(result.failure.step,"denial");
  assert.equal(result.failure.phase,gate);
  assert.equal(result.failure.code,throws?"unverified":"denial");
  assert.equal(result.closure.independentCheckRequired,true);
  assert.deepEqual(result.closure.failures,[]);
  assert.ok(stats.closed);
  assert.deepEqual(stats.drivers,gate==="E"?["E"]:["E","F"]);
 }
}
await reject(f=>{const id=f.history[core][0].versions[0].version_id;f.versions.get(id).id="wrong"},"version.identity");
console.log("PASS version mismatch diagnostic and independent denial closure on E/F false or throw");
