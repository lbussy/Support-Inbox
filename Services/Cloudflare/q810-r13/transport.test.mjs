import assert from "node:assert/strict";
import {operator} from "./operator.mjs";
import {report} from "./failure.mjs";
import {settle} from "./settle.mjs";
let ticks=0;
await settle(()=>{},async n=>ticks+=n);
assert.equal(ticks,10000);
await assert.rejects(settle(()=>{if(ticks===11000)throw Error("halt")},async n=>ticks+=n),/halt/);
const config={HOST:"si-q810-r2.offline.workers.dev",START:String(Date.now()-1000),PHASE:"E",
 ACCOUNT:"a".repeat(32),DRIVER:"1".repeat(64),STOP:"2".repeat(64),TOKEN:"b".repeat(40),
 VERSION:"12345678-1234-1234-1234-123456789012"};
const fault=code=>{throw Object.assign(Error(config.DRIVER),{cause:{code}})};
const cases={
 dns:()=>fault("ENOTFOUND"),socket:()=>fault("ECONNRESET"),tls:()=>fault("CERT_HAS_EXPIRED"),
 timeout:()=>fault("ETIMEDOUT"),connect:()=>fault(config.TOKEN),
 http:()=>new Response("x".repeat(3000),{status:404}),
 size:status=>new Response("x".repeat(2049),{status}),
 body:status=>new Response(new ReadableStream({start(c){c.error(Error(config.TOKEN))}}),{status}),
 redirect:()=>({status:302,redirected:true})
};
import {operator as old} from "./operator12.mjs";
for(const problem of ["http","dns","body","size"]){
 let attempts=0;
 await assert.rejects(old(config,async()=>{
  if(++attempts===1)return cases[problem](403);
  return fault("ECONNRESET");
 }).run(),error=>{
   assert.equal(report(error).reason,"control.transport");
   assert.equal(report(error).http,undefined);
   return true;
 });
 assert.equal(attempts,2);
}
console.log("PASS R12 indistinguishable HTTP, DNS, stream and size errors reproduced");
let tested=0;
for(let target=1;target<=5;target++)for(const [reason,simulate] of Object.entries(cases)){
 let count=0;
 const driver=operator(config,async req=>{
  count++;
  if(count===target)return simulate(target===5?200:403);
  if(count>target){assert.ok(req.url.endsWith("/stop"));return fault("ECONNRESET")}
  return new Response(null,{status:403});
 });
 await assert.rejects(driver.run(),err=>{
  const d=report(err);
  assert.equal(d.reason,"control."+reason);
  assert.equal(d.control.step,target);
  assert.equal(d.control.action,["anonymous","stopAsDriver","driverAsStop","wrongPhase","authenticated"][target-1]);
  assert.ok(Number.isInteger(d.control.elapsed));
  if(reason==="http")assert.equal(d.http,404);
  assert.equal(d.emergency.stage,"socket");
  assert.equal(d.shutdown,"unverified");
  for(const secret of [config.DRIVER,config.TOKEN,config.STOP])assert.ok(!JSON.stringify(d).includes(secret));
  return true;
 });
 assert.equal(count,target+1);
 tested++;
}
console.log("PASS R13 transport faults, single emergency stop and redaction",tested);
