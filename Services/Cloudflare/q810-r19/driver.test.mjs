import {report} from "./failure.mjs";
import assert from "node:assert/strict";
import {operator} from "./operator.mjs";
import {ops} from "./plan.mjs";
let now=Date.now();
Date.now=()=>now;
for(const scenario of ["ok","E","EextraProbe","EextraStop","negative","dupResult","roundResult","oversize","redirect","timeout"]){
 const c={HOST:"si-q810-r2.offline.workers.dev",START:String(now-1000),PHASE:scenario.startsWith("E")?"E":"F",DRIVER:"1".repeat(64),STOP:"2".repeat(64),
 ACCOUNT:"a".repeat(32),TOKEN:"b".repeat(40),VERSION:"12345678-1234-1234-1234-123456789012"};
 let step=0,stops=0,reads=0,links=0,op,queries=0,denials=0;
 const transport=async req=>{
  assert.equal(new URL(req.url).hostname,c.HOST);
  op=req.url.split("/").pop();
  assert.ok(!req.headers.get("Authorization")?.includes(c.TOKEN));
  const headers={"Cache-Control":"no-store"};
  if(c.PHASE==="E"&&(denials++<4||stops))return new Response(null,{status:403});
  if(op==="stop"){stops++;if(scenario==="EbadStop")throw Error(c.STOP);return Response.json(scenario==="EextraStop"?{stopped:true,extra:true}:{stopped:true},{headers})}
  step++;
  if(op==="probe")return Response.json(scenario==="EextraProbe"?{probe:true,extra:true}:{probe:true},{headers});
  if(scenario==="redirect")return Response.redirect("https://wrong.invalid");
  if(scenario==="oversize")return new Response("x".repeat(2049));
  if(scenario==="timeout")throw Error("offline fault");
  if(["closed","pr","repeat"].includes(op))reads++;
  if(op==="race")reads+=2;
  if(["race","followup","private","partial","shutdown"].includes(op))links+=2;
  if(["dupResult","roundResult"].includes(scenario)){
   const bad=scenario==="dupResult"?'"result":503,"resu\\u006ct":200':'"result":200.0000000000000001';
   return new Response('{"op":"race",'+bad+',"step":1,"reads":2,"links":2,"bytes":400}',{headers});
  }
  return Response.json({op,result:ops[op],step,reads,links,bytes:scenario==="negative"?-1:4096},{headers});
 };
 const saved=[];
 const client=operator(c,transport,row=>saved.push(row));
 if(["ok","E"].includes(scenario)){
  const accepted=await client.run();
  assert.equal(saved.length,step+1);
  assert.equal(saved.at(-1).operation,"stop");
  assert.equal(accepted.reports.length,scenario.startsWith("E")?1:9);
 }else await assert.rejects(client.run(),error=>{
  const detail=report(error);
  assert.equal(detail.shutdown,scenario==="EextraStop"?"unverified":"acknowledged");
  assert.equal(saved.length,scenario==="EextraStop"?1:0);
  const safe=JSON.stringify(detail);
  for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT,"Informacja"])assert.ok(!safe.includes(value));
  return error.message==="Q810 halted";
 });
 if(scenario==="EextraStop")await assert.rejects(client.stop());else await client.stop();
 assert.equal(stops,1);
 await assert.rejects(client.run());
}
console.log("PASS E/F functional records, denial, malformed responses, shutdown and no replay");
