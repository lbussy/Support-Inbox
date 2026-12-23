import assert from "node:assert/strict";
import {operator} from "./operator.mjs";
import {review} from "./metrics.mjs";
import {ops} from "./plan.mjs";
const c={HOST:"si-q810-r1.offline.workers.dev",START:String(Date.now()-1000),PHASE:"F",DRIVER:"1".repeat(64),STOP:"2".repeat(64)};
const measure=({op})=>({clear:true,rows:["object","worker"].map(layer=>({layer,operation:op,cpu:2,precision:1}))});
for(const invalid of [null,{clear:true,rows:[]},{clear:false,rows:[]}, {clear:true,rows:[{layer:"worker",operation:"test",cpu:2,precision:1}]}])
 assert.throws(()=>review("test",invalid));
const bad=measure({op:"test"});
bad.rows[0].cpu=7;
assert.throws(()=>review("test",bad));
for(const scenario of ["ok","oversize","redirect","gap","timeout"]){
 let step=0,stops=0,reads=0,links=0;
 const transport=async req=>{
  const op=req.url.split("/").pop();
  const headers={"Cache-Control":"no-store"};
  if(op==="stop"){stops++;return Response.json({stopped:true},{headers})}
  step++;
  if(scenario==="redirect")return Response.redirect("https://wrong.invalid");
  if(scenario==="oversize")return new Response("x".repeat(2049));
  if(scenario==="timeout")throw Error("offline fault");
  if(["closed","pr","repeat"].includes(op))reads++;
  if(op==="race")reads+=2;
  if(["race","followup","private","partial","shutdown"].includes(op))links+=2;
  return Response.json({op,result:ops[op],step,reads,links,bytes:4096},{headers});
 };
 const client=operator(c,scenario==="gap"?()=>null:measure,transport);
 if(scenario==="ok")assert.equal((await client.run()).reports.length,25);
 else await assert.rejects(client.run());
 assert.equal(step,scenario==="ok"?25:1);
 assert.equal(stops,1);
 await assert.rejects(client.run());
}
console.log("PASS driver limits, stop, redirects, timeout, CPU evidence and no replay");
