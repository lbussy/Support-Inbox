import {isIP} from "node:net";
function checkMetadata(value){
 if(!value||typeof value!=="object")return;
 for(const [key,item] of Object.entries(value)){
  if(/^(clientIp|cf-connecting-ip|x-forwarded-for)$/i.test(key))check(typeof item==="string"&&isIP(item)>0);
  else checkMetadata(item);
 }
}
import {check,within} from "./plan.mjs";
const script="si-q810-r2-core";
export function collector(c,transport,pause){
 const {ACCOUNT,TOKEN,VERSION,PHASE}=c;
 check(/^[a-f0-9]{32}$/.test(ACCOUNT)&&/^[a-zA-Z0-9_-]{32,256}$/.test(TOKEN)&&
  ![c.DRIVER,c.STOP].includes(TOKEN)&&/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(VERSION));
 const seen=new Set();
 let queries=0;
 return async(op,from,to)=>{
  check(++queries<=(PHASE==="E"?2:26)&&to>=from&&to-from<=12000);
  await pause(65000);
  check(within(c)&&Date.now()>=to+65000&&Date.now()<=to+75000);
  const url="https://api.cloudflare.com/client/v4/accounts/"+ACCOUNT+"/workers/observability/telemetry/query";
  const body=JSON.stringify({view:"events",queryId:"q810-"+PHASE+"-"+op,timeframe:{from:from-1000,to:to+1000},
    limit:8,parameters:{datasets:["cloudflare-workers"],filters:[{key:"$workers.scriptName",type:"string",operation:"eq",value:script}]}});
  const r=await transport(new Request(url,{method:"POST",redirect:"error",body,
   headers:{Authorization:"Bearer "+TOKEN,"Content-Type":"application/json"},signal:AbortSignal.timeout(10000)}));
  check(r.status===200&&!r.redirected&&(!r.url||r.url===url)&&r.headers.get("content-type")?.split(";")[0]==="application/json");
  const reader=r.body.getReader(),buf=new Uint8Array(32768);
  let size=0;
  for(;;){
   const {done,value}=await reader.read();
   if(done)break;
   if(size+value.length>buf.length){await reader.cancel();check(false)}
   buf.set(value,size);size+=value.length;
  }
  const {success,result,errors,messages}=JSON.parse(new TextDecoder("utf8",{fatal:true}).decode(buf.subarray(0,size)));
  check(within(c)&&success===true&&[errors,messages].every(a=>a===undefined||(Array.isArray(a)&&!a.length))&&result.events.count===4&&
   result.events.events.length===4&&!result.truncated&&!result.events.truncated&&result.run.status==="COMPLETED"&&
   result.run.accountId===ACCOUNT&&!result.run.dry&&[result.statistics,result.run.statistics].every(s=>(s?.abr_level??1)===1));
  const events=result.events.events;
  for(const entry of events){
   const {$metadata:m,$workers:w,timestamp:t}=entry;
   checkMetadata(entry);
   const raw=JSON.stringify(entry);
   check(entry.dataset==="cloudflare-workers"&&![TOKEN,c.DRIVER,c.STOP].some(secret=>raw.includes(secret))&&
    !/authorization|bearer |"(?:request|headers|body|cookies?|url|pin|password|token|secret|credentials?|diagnostic(?:s|Content)?|payload)"\s*:/i.test(raw));
   check(Number.isSafeInteger(t)&&t>=from-1000&&t<=to+1000&&w.scriptName===script&&
    w.scriptVersion.id===VERSION&&!w.truncated&&!entry.truncated&&(entry.sampleInterval??1)===1&&(!w.outcome||w.outcome==="ok")&&
    typeof m.requestId==="string"&&m.requestId.length&&typeof m.id==="string"&&m.id.length&&!seen.has(m.id)&&
    (m.sampleInterval??1)===1);
   seen.add(m.id);
  }
  return ["worker","object"].map(layer=>{
   const pair=events.filter(e=>e.$workers.executionModel===(layer==="worker"?"stateless":"durableObject"));
   const log=pair.find(e=>e.$metadata.type==="cf-worker-log");
   const event=pair.find(e=>e.$metadata.type==="cf-worker-event");
   check(pair.length===2&&log&&event&&log.$metadata.message==="q810."+PHASE+"."+op+"."+layer&&
    log.$metadata.requestId===event.$metadata.requestId);
   const {cpuTimeMs:cpu,wallTimeMs:wall,outcome}=event.$workers;
   check(outcome==="ok"&&Number.isSafeInteger(cpu)&&cpu>=0&&Number.isSafeInteger(wall)&&wall>=0);
   return {operation:op,layer,cpu,wall,precision:1};
  });
 };
}
