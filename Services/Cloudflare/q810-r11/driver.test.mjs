import {collector as r10} from "./r10-telemetry.mjs";
import {collector as legacy} from "./legacy.mjs";
import {report} from "./failure.mjs";
import assert from "node:assert/strict";
import {operator} from "./operator.mjs";
import {ops} from "./plan.mjs";
let now=Date.now();
Date.now=()=>now;
const faults={
 Einfo:"query.continuation",Elink:"query.continuation",Etotal:"query.continuation",
 Eescaped:"event.privacy",EescapedSecret:"event.privacy",Efractional:"query.number",Epartial:"query.sampling",
 ErootCut:"query.sampling",ErootStats:"query.sampling",Emore:"query.continuation",
 Ecursor:"query.continuation",Epages:"query.continuation",
 Enonobject:"query.envelope",EduplicateKey:"query.duplicate",EexpiredResponse:"query.expired",
 EnoSuccess:"query.successMissing",EbadSuccess:"query.successType",Efalse:"query.unsuccessful",
 Eerrors:"query.errorsPresent",Emessages:"query.messagesPresent",EerrorType:"query.errorsType",
 EmessageType:"query.messagesType",EnoResult:"query.result",EnoRun:"query.run",EnoEvents:"query.events",
 EnullCut:"query.count",EnullPrivate:"event.privacy",EnullWrong:"query.account"
};
for(const scenario of [...Object.keys(faults),"Enull","EnullErrors","EnullMessages","Eempty","ok","E","Ealternate","Estructured","EextraProbe","EextraStop","negative","EmetaCut","ErunCut","EgroupSample","Eblank","Eencoded","Econflict","EsourceConflict","Edry","EinvalidJSON","EprivacyExtra","Ecross","Enoid","Eprivate","EbadStop","EbadMarker","Egap","invalidIP","pin","diagnostic","wrongAccount","partial","abr","headers","secret","dataset","oversize","redirect","gap","timeout","version","wrongLayer","wrongId","duplicate","cpu","missing","fraction","extra","sample","truncated","scope","overflow","queryRedirect","expired","stale","badStop","reused","clock","status","outcome"]){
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
    case "Ealternate":for(const e of events){
     e.$workers.requestId=e.$metadata.requestId;delete e.$metadata.requestId;
     e.source=e.$metadata.message;delete e.$metadata.message;
    }break;
    case "Estructured":for(const e of events){
     e.source={message:e.$metadata.message};delete e.$metadata.message;
    }break;
    case "EsourceConflict":events[1].source={message:"q810.wrong"};break;
    case "EprivacyExtra":events.push({pin:"fake"});break;
    case "EinvalidJSON":return new Response("{",{headers:{"Content-Type":"application/json"}});
    case "Eencoded":events[0].source=JSON.stringify({pin:"fixture"});break;
    case "EmetaCut":events[1].$metadata.truncated=true;break;
    case "Eblank":events[0].$metadata.id=" ";break;
    case "Econflict":w.requestId="conflicting";break;
    case "Ecross":w.requestId=events[0].$metadata.requestId;delete events[0].$metadata.requestId;break;
    case "Enoid":delete events[0].$metadata.requestId;break;
    case "EbadMarker":events[1].source=events[1].$metadata.message;events[1].$metadata.message="wrong";break;
    case "Eprivate":throw Error(c.TOKEN);
    case "EbadStop":events.pop();break;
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
   const body={success:true,result:{
    run:{truncated:scenario==="ErunCut",dry:scenario==="Edry",accountId:scenario==="wrongAccount"?"other":c.ACCOUNT,status:scenario==="partial"?"STARTED":"COMPLETED"},
    statistics:{abr_level:scenario==="abr"?2:1},events:{sampleInterval:scenario==="EgroupSample"?2:1,events,count:events.length}}};
   switch(scenario){
    case "Einfo":body.result_info={cursors:{after:c.TOKEN}};break;
    case "Etotal":body.result.events.total_count=5;break;
    case "Epartial":body.result.run.partial=true;break;
    case "Elink":return Response.json(body,{headers:{Link:'<https://offline.invalid>; rel="next"'}});
    case "Eescaped":events[0].source='{"p\\u0069n":"fixture"}';break;
    case "EescapedSecret":events[0].source='{"text":"\\u0062'+c.TOKEN.slice(1)+'"}';break;
    case "Efractional":return new Response(JSON.stringify(body).replace('"cpuTimeMs":2','"cpuTimeMs":2.00000000000000001'),{headers:{"Content-Type":"application/json"}});
    case "ErootCut":body.truncated=true;break;
    case "ErootStats":body.statistics={sampleInterval:2};break;
    case "Emore":body.result.events.has_more=true;break;
    case "Ecursor":body.result.cursors={after:c.TOKEN};break;
    case "Epages":body.next_page=2;break;
    case "Enonobject":return Response.json(null);
    case "EduplicateKey":return new Response('{"succ\\u0065ss":false,'+JSON.stringify(body).slice(1),{headers:{"Content-Type":"application/json"}});
    case "EexpiredResponse":now+=14400000;break;
    case "EnoSuccess":delete body.success;break;
    case "EbadSuccess":body.success="true";break;
    case "Efalse":body.success=false;break;
    case "Eerrors":body.errors=[{message:c.TOKEN}];break;
    case "Emessages":body.messages=[c.STOP];break;
    case "EerrorType":body.errors={};break;
    case "EmessageType":body.messages="";break;
    case "EnoResult":body.result=null;break;
    case "EnoRun":delete body.result.run;break;
    case "EnoEvents":body.result.events=[];break;
    case "EnullErrors":body.errors=null;break;
    case "EnullMessages":body.messages=null;break;
    case "Eempty":body.errors=[];body.messages=[];break;
    case "Enull":case "EnullCut":case "EnullPrivate":case "EnullWrong":
     body.errors=body.messages=null;
     if(scenario==="EnullCut")events.pop();
     if(scenario==="EnullPrivate")events[0].pin="fixture";
     if(scenario==="EnullWrong")body.result.run.accountId="other";
   }
   return Response.json(body);
  }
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
  return Response.json({op,result:ops[op],step,reads,links,bytes:scenario==="negative"?-1:4096},{headers});
 };
 if(["Enull","EnullErrors","EnullMessages"].includes(scenario)){
  op="probe";
  let stage;
  const old=r10(c,transport,async ms=>{now+=ms},s=>{stage=s});
  await assert.rejects(old(op,now,now));
  assert.equal(stage,"query.response");
  assert.equal(queries,1);
  queries=0;
 }
 if(scenario==="Ealternate"){
  op="probe";
  const old=legacy(c,transport,async ms=>{now+=ms});
  await assert.rejects(old(op,now,now));
  queries=0;
 }
 const client=operator(c,transport,async ms=>{now+=scenario==="expired"?14400000:scenario==="clock"?0:ms});
 if(["Enull","EnullErrors","EnullMessages","Eempty","ok","E","Ealternate","Estructured"].includes(scenario)){
  assert.equal((await client.run()).reports.length,scenario.startsWith("E")?1:25);
  assert.equal(queries,step+1);
 }else await assert.rejects(client.run(),error=>{
  const detail=report(error);
  const expected={...faults,Eencoded:"event.privacy",EmetaCut:"event.sample",ErunCut:"query.sampling",EgroupSample:"query.sampling",Eblank:"event.identity",Edry:"query.status",EprivacyExtra:"event.privacy",EinvalidJSON:"query.decode",EsourceConflict:"pair.marker",Egap:"query.count",EbadStop:"query.count",Eprivate:"query.transport",Econflict:"pair.request",Ecross:"pair.request",Enoid:"pair.request",EbadMarker:"pair.marker",
    cpu:"cpu.margin",missing:"pair.time",invalidIP:"event.privacy",pin:"event.privacy",wrongAccount:"query.account",status:"query.http",partial:"query.status",version:"event.version",clock:"query.delay",badStop:"query.count"};
  if(faults[scenario]){
   assert.equal(detail.operation,"probe");
   assert.equal(detail.http,200);
   assert.equal(queries,1);
  }
  if(scenario==="cpu")assert.equal(detail.layer,"worker");
  assert.ok(detail&&detail.reason!=="unverified",scenario);
  if(expected[scenario])assert.equal(detail.reason,expected[scenario],scenario);
  assert.equal(detail.shutdown,["EbadStop","EextraStop"].includes(scenario)?"unverified":"acknowledged");
  if(scenario==="EbadStop")assert.equal(detail.operation,"probe");
  for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT])assert.ok(!JSON.stringify(detail).includes(value));
  return error.message==="Q810 halted";
 });
 assert.equal(step,["ok","badStop"].includes(scenario)?25:scenario==="reused"?2:1,scenario);
 if(["EbadStop","EextraStop"].includes(scenario))await assert.rejects(client.stop());else await client.stop();
 assert.equal(stops,1);
 await assert.rejects(client.run());
}
console.log("PASS R10 query.response reproduced for three null variants, R11 offline telemetry, E/F, failure stop and no replay");
