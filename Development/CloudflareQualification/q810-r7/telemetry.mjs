import {isIP} from "node:net";
function checkMetadata(value){
 if(typeof value==="string"){
  // Serialized source fields can contain sensitive keys hidden by JSON escaping.
  check(!/authorization|bearer\s|"(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)"\s*:/i.test(value));
  return;
 }
 if(!value||typeof value!=="object")return;
 for(const [key,item] of Object.entries(value)){
  if(/^(clientIp|cf-connecting-ip|x-forwarded-for)$/i.test(key))check(typeof item==="string"&&isIP(item)>0);
  else checkMetadata(item);
 }
}
import {check,within} from "./plan.mjs";
function complete(v){
 return v!==null&&typeof v==="object"&&!Array.isArray(v)&&
  (v.truncated===undefined||v.truncated===false)&&
  (v.sampleInterval===undefined||v.sampleInterval===1)&&
  (v.abr_level===undefined||v.abr_level===1);
}
const script="si-q810-r2-core";
export function collector(c,transport,pause,mark=()=>{}){
 const {ACCOUNT,TOKEN,VERSION,PHASE}=c;
 check(/^[a-f0-9]{32}$/.test(ACCOUNT)&&/^[a-zA-Z0-9_-]{32,256}$/.test(TOKEN)&&
  ![c.DRIVER,c.STOP].includes(TOKEN)&&/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(VERSION));
 const seen=new Set();
 let queries=0;
 return async(op,from,to)=>{
  mark("query.window",op);
  check(++queries<=(PHASE==="E"?2:26)&&to>=from&&to-from<=12000);
  mark("query.delay");
  await pause(65000);
  check(within(c)&&Date.now()>=to+65000&&Date.now()<=to+75000);
  const url="https://api.cloudflare.com/client/v4/accounts/"+ACCOUNT+"/workers/observability/telemetry/query";
  const body=JSON.stringify({view:"events",queryId:"q810-"+PHASE+"-"+op,timeframe:{from:from-1000,to:to+1000},
    limit:8,parameters:{datasets:["cloudflare-workers"],filters:[{key:"$workers.scriptName",type:"string",operation:"eq",value:script}]}});
  mark("query.transport");
  const r=await transport(new Request(url,{method:"POST",redirect:"error",body,
   headers:{Authorization:"Bearer "+TOKEN,"Content-Type":"application/json"},signal:AbortSignal.timeout(10000)}));
  mark("query.http",op,r.status);
  check(r.status===200&&!r.redirected&&(!r.url||r.url===url));
  mark("query.format");
  check(r.headers.get("content-type")?.split(";")[0]==="application/json");
  mark("query.size");
  const reader=r.body.getReader(),buf=new Uint8Array(32768);
  let size=0;
  for(;;){
   const {done,value}=await reader.read();
   if(done)break;
   if(size+value.length>buf.length){await reader.cancel();check(false)}
   buf.set(value,size);size+=value.length;
  }
  mark("query.decode");
  const {success,result,errors,messages}=JSON.parse(new TextDecoder("utf8",{fatal:true}).decode(buf.subarray(0,size)));
  // Inspect all returned events even when the envelope itself fails validation.
  if(Array.isArray(result?.events?.events)){
   mark("event.privacy");
   for(const entry of result.events.events){
    checkMetadata(entry);
    const raw=JSON.stringify(entry);
    check(![TOKEN,c.DRIVER,c.STOP].some(secret=>raw.includes(secret))&&
     !/authorization|bearer |"(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)"\s*:/i.test(raw));
   }
  }
  mark("query.response");
  check(within(c)&&success===true&&[errors,messages].every(a=>a===undefined||(Array.isArray(a)&&!a.length)));
  mark("query.status");
  check(result.run.status==="COMPLETED"&&result.run.dry===false);
  mark("query.account");
  check(result.run.accountId===ACCOUNT);
  mark("query.sampling");
  check([result,result.run,result.events].every(complete)&&
    [result.statistics,result.run.statistics,result.events.statistics].every(s=>s===undefined||complete(s)));
  const events=result.events.events;
  mark("query.count",op,r.status,result.events.count);
  check(Array.isArray(events));
  check(result.events.count===4&&events.length===4);
  for(const {$metadata:m,$workers:w,timestamp:t,...entry} of events){
   mark("event.dataset");
   check(entry.dataset==="cloudflare-workers"&&w.scriptName===script&&(m.account===undefined||m.account===ACCOUNT));
   mark("event.time");
   check(Number.isSafeInteger(t)&&t>=from-1000&&t<=to+1000);
   mark("event.version");
   check(w.scriptVersion.id===VERSION);
   mark("event.sample");
   check([entry,m,w].every(complete));
   mark("event.identity");
   check(typeof m.id==="string"&&m.id.trim().length&&m.id.trim()===m.id&&!seen.has(m.id));
   seen.add(m.id);
   mark("event.outcome");
   check(w.outcome===undefined||w.outcome==="ok");
   mark("event.model");
   check(["stateless","durableObject"].includes(w.executionModel));
  }
  return ["worker","object"].map(layer=>{
   const pair=events.filter(e=>e.$workers.executionModel===(layer==="worker"?"stateless":"durableObject"));
   const log=pair.find(e=>e.$metadata.type==="cf-worker-log");
   const event=pair.find(e=>e.$metadata.type==="cf-worker-event");
   mark("pair.type",op,undefined,undefined,layer);
   check(pair.length===2&&log&&event);
   mark("pair.marker");
   const marker="q810."+PHASE+"."+op+"."+layer;
   const message=log.$metadata.message;
   const source=typeof log.source==="string"?log.source:log.source?.message;
   check(message===undefined?source===marker:message===marker);
   if(source!==undefined)check(source===marker);
   mark("pair.request");
   // Require both records to carry the same key in a common location.
   const fields=pair.map(e=>[e.$metadata.requestId,e.$workers.requestId]);
   const ids=fields.flat().filter(v=>v!==undefined);
   check(fields[0].some((id,i)=>typeof id==="string"&&id.trim().length&&id.trim()===id&&id===fields[1][i])&&new Set(ids).size===1);
   mark("pair.time");
   const {cpuTimeMs:cpu,wallTimeMs:wall,outcome}=event.$workers;
   check(outcome==="ok"&&Number.isSafeInteger(cpu)&&cpu>=0&&Number.isSafeInteger(wall)&&wall>=0);
   return {operation:op,layer,cpu,wall,precision:1};
  });
 };
}
