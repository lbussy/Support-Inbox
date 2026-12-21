import assert from "node:assert/strict";
import {operator} from "./operator.mjs";
import {ops} from "./plan.mjs";
let now=Date.now();
Date.now=()=>now;
for(const scenario of ["ok","E","Egap","invalidIP","pin","diagnostic","wrongAccount","partial","abr","headers","secret","dataset","oversize","redirect","gap","timeout","version","wrongLayer","wrongId","duplicate","cpu","missing","fraction","extra","sample","truncated","scope","overflow","queryRedirect","expired","stale","badStop","reused","clock","status","outcome"]){
 const c={HOST:"si-q810-r2.offline.workers.dev",START:String(now-1000),PHASE:scenario.startsWith("E")?"E":"F",DRIVER:"1".repeat(64),STOP:"2".repeat(64),
 ACCOUNT:"a".repeat(32),TOKEN:"b".repeat(40),VERSION:"12345678-1234-1234-1234-123456789012"};
 let step=0,stops=0,reads=0,links=0,op,queries=0,denials=0;
 const transport=async req=>{
  if(new URL(req.url).hostname==="api.cloudflare.com"){
   queries++;
   assert.equal(req.url,"https://api.cloudflare.com/client/v4/accounts/"+c.ACCOUNT+"/workers/observability/telemetry/query");
   assert.equal(req.redirect,"error");
   assert.equal(req.headers.get("Authorization"),"Bearer "+c.TOKEN);
   const q=await req.json();
   assert.deepEqual(q.parameters.filters,[{key:"$workers.scriptName",type:"string",operation:"eq",value:"si-q810-r2-core"}]);
   const events=["worker","object"].flatMap((layer,i)=>["cf-worker-event","cf-worker-log"].map((type,j)=>({
    dataset:"cloudflare-workers",timestamp:q.timeframe.from+1000,$metadata:{id:[scenario==="reused"?0:queries,i,j].join("."),requestId:"r"+i,type,message:"q810."+c.PHASE+"."+op+"."+layer},
    $workers:{scriptName:"si-q810-r2-core",scriptVersion:{id:c.VERSION},executionModel:i?"durableObject":"stateless",outcome:"ok",cpuTimeMs:2,wallTimeMs:5}
   })));
   const w=events[0].$workers;
   switch(scenario){
    case "ok":w.clientIp="192.0.2.1";w["cf-connecting-ip"]="2001:db8::1";break;
    case "invalidIP":w.clientIp="invalid";break;
    case "pin":w.event={pin:"fixture"};break;
    case "diagnostic":w.event={diagnosticContent:"fixture"};break;
    case "headers":w.event={request:{headers:{}}};break;
    case "secret":events[1].source=c.TOKEN;break;
    case "dataset":events[2].dataset="other";break;
    case "Egap":case "gap":events.pop();break;
    case "version":w.scriptVersion.id="old";break;
    case "wrongLayer":w.executionModel="durableObject";break;
    case "wrongId":events[1].$metadata.requestId="other";break;
    case "duplicate":events[3]=events[2];break;
    case "cpu":w.cpuTimeMs=7;break;
    case "missing":delete w.cpuTimeMs;break;
    case "fraction":w.cpuTimeMs=.5;break;
    case "extra":events.push(events[0]);break;
    case "sample":events[0].$metadata.sampleInterval=2;break;
    case "truncated":w.truncated=true;break;
    case "scope":w.scriptName="other";break;
    case "overflow":return Response.json("a".repeat(32768));
    case "queryRedirect":return Response.redirect("https://wrong.invalid");
    case "stale":events[0].timestamp=1;break;
    case "badStop":if(op==="stop")events.pop();break;
    case "status":return new Response(null,{status:429});
    case "outcome":w.outcome="exception";break;
   }
   return Response.json({success:true,result:{
    run:{accountId:scenario==="wrongAccount"?"other":c.ACCOUNT,status:scenario==="partial"?"STARTED":"COMPLETED"},
    statistics:{abr_level:scenario==="abr"?2:1},events:{events,count:events.length}}});
  }
  op=req.url.split("/").pop();
  assert.ok(!req.headers.get("Authorization")?.includes(c.TOKEN));
  const headers={"Cache-Control":"no-store"};
  if(c.PHASE==="E"&&(denials++<4||stops))return new Response(null,{status:403});
  if(op==="stop"){stops++;return Response.json({stopped:true},{headers})}
  step++;
  if(op==="probe")return Response.json({probe:true},{headers});
  if(scenario==="redirect")return Response.redirect("https://wrong.invalid");
  if(scenario==="oversize")return new Response("x".repeat(2049));
  if(scenario==="timeout")throw Error("offline fault");
  if(["closed","pr","repeat"].includes(op))reads++;
  if(op==="race")reads+=2;
  if(["race","followup","private","partial","shutdown"].includes(op))links+=2;
  return Response.json({op,result:ops[op],step,reads,links,bytes:4096},{headers});
 };
 const client=operator(c,transport,async ms=>{now+=scenario==="expired"?14400000:scenario==="clock"?0:ms});
 if(["ok","E"].includes(scenario)){
  assert.equal((await client.run()).reports.length,scenario==="E"?1:25);
  assert.equal(queries,step+1);
 }else await assert.rejects(client.run(),/Q810 halted/);
 assert.equal(step,["ok","badStop"].includes(scenario)?25:scenario==="reused"?2:1,scenario);
 await client.stop();
 assert.equal(stops,1);
 await assert.rejects(client.run());
}
console.log("PASS offline telemetry, E/F, failure stop and no replay");
