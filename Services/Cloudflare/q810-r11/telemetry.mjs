import {isIP} from "node:net";
function checkMetadata(value,secrets,depth=0){
 check(depth<=48);
 if(typeof value==="string"){
  check(!secrets.some(s=>value.includes(s)));
  if(/^\s*[\[{]/.test(value)){
   uniqueKeys(value);
   checkMetadata(JSON.parse(value),secrets,depth+1);
  }
  // Serialized source fields can contain sensitive keys hidden by JSON escaping.
  check(!/authorization|bearer\s|"(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)"\s*:/i.test(value));
  return;
 }
 if(!value||typeof value!=="object")return;
 for(const [key,item] of Object.entries(value)){
  check(!/^(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)$/i.test(key));
  check(!secrets.some(s=>key.includes(s)));
  if(/^(clientIp|cf-connecting-ip|x-forwarded-for)$/i.test(key))check(typeof item==="string"&&isIP(item)>0);
  else checkMetadata(item,secrets,depth+1);
 }
}
import {check,within} from "./plan.mjs";
function complete(v){
 return v!==null&&typeof v==="object"&&!Array.isArray(v)&&
  (v.partial===undefined||v.partial===false)&&
  (v.sampled===undefined||v.sampled===false)&&
  (v.truncated===undefined||v.truncated===false)&&
  (v.sampleInterval===undefined||v.sampleInterval===1)&&
  (v.abr_level===undefined||v.abr_level===1);
}
// Reject duplicate keys before relying on the values selected by JSON.parse.
function uniqueKeys(text){
 const stack=[];
 for(const [token] of text.matchAll(/"(?:[^"\\]|\\.)*"\s*:?|[{}]/g)){
  if(token==="{")stack.push(new Set());
  else if(token==="}")stack.pop();
  else if(token.endsWith(":")){
   const key=JSON.parse(token.slice(0,-1)),keys=stack.at(-1);
   check(!keys.has(key));
   keys.add(key);
  }
 }
}
const record=v=>v!==null&&typeof v==="object"&&!Array.isArray(v);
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
  const text=new TextDecoder("utf8",{fatal:true}).decode(buf.subarray(0,size));
  const response=JSON.parse(text);
  mark("query.duplicate");
  uniqueKeys(text);
  mark("query.number");
  // Check source tokens before accepting rounded or underflowed JSON numbers.
  let numeric=false;
  for(const [token] of text.matchAll(/"(?:[^"\\]|\\.)*"\s*:?|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|[{}\[\]]/g)){
   if(numeric&&/^[-0-9]/.test(token))check(/^(0|[1-9]\d*)$/.test(token)&&Number.isSafeInteger(Number(token)));
   numeric=token.endsWith(":")&&["cpuTimeMs","wallTimeMs","timestamp","count","total_count","page","total_pages","abr_level","sampleInterval"].includes(JSON.parse(token.slice(0,-1)));
  }
  mark("query.envelope");
  check(record(response));
  const {success,result,errors,messages}=response;
  // Inspect all returned events even when the envelope itself fails validation.
  if(Array.isArray(result?.events?.events)){
   mark("event.privacy");
   for(const entry of result.events.events){
    checkMetadata(entry,[TOKEN,c.DRIVER,c.STOP]);
    const raw=JSON.stringify(entry);
    check(![TOKEN,c.DRIVER,c.STOP].some(secret=>raw.includes(secret))&&
     !/authorization|bearer |"(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)"\s*:/i.test(raw));
   }
  }
  mark("query.expired");
  check(within(c));
  mark("query.successMissing");
  check(Object.hasOwn(response,"success"));
  mark("query.successType");
  check(typeof success==="boolean");
  mark("query.unsuccessful");
  check(success===true);
  for(const [name,list] of [["errors",errors],["messages",messages]]){
   if(list===undefined||list===null)continue;
   mark("query."+name+"Type");
   check(Array.isArray(list));
   mark("query."+name+"Present");
   check(list.length===0);
  }
  mark("query.result");
  check(record(result));
  mark("query.run");
  check(record(result.run));
  mark("query.events");
  check(record(result.events));
  mark("query.status");
  check(result.run.status==="COMPLETED"&&result.run.dry===false);
  mark("query.account");
  check(result.run.accountId===ACCOUNT);
  mark("query.sampling");
  check([response,result,result.run,result.events].every(complete)&&
    [response.statistics,result.statistics,result.run.statistics,result.events.statistics].every(s=>s===undefined||complete(s)));
  mark("query.continuation");
  for(const header of ["link","content-range","x-next-page","x-next-cursor","x-has-more"])check(!r.headers.has(header));
  const groups=[response,result,result.run,result.events];
  for(const group of [...groups,...groups.map(g=>g.statistics).filter(Boolean)]){
   check(group.result_info==null&&group.pagination==null);
   check(group.total_count===undefined||group.total_count===4);
   check(group.total_pages===undefined||group.total_pages===1);
   check(group.page===undefined||group.page===1);
   check(group.hasMore===undefined||group.hasMore===false);
   for(const key of ["next","next_page","next_cursor","cursor","nextPage","nextCursor"]){
    const v=group[key];
    check(v===undefined||v===null||v==="");
   }
   check(group.has_more===undefined||group.has_more===false);
   const cursors=group.cursors;
   check(cursors==null||(record(cursors)&&Object.entries(cursors).every(
    ([k,v])=>["before","after"].includes(k)&&(v===null||v===""))));
  }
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
