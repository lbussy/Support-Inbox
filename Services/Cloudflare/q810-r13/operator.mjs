import {halt} from "./failure.mjs";
// No action at import. Supply only the Gate C frozen private configuration.
// This module never provisions resources or creates a campaign clock.
import {driver} from "./driver.mjs";
import {check,host,within} from "./plan.mjs";
import {review} from "./metrics.mjs";

import {collector} from "./telemetry.mjs";
export function operator(config,transport=globalThis.fetch,pause=ms=>new Promise(resolve=>setTimeout(resolve,ms))){
 config=Object.freeze({...config});
 let ordinal=0,primary,emergency;
 let frozen=false,stopped=false,stage,operation,status,count,layer;
 function mark(code,op,http,events,model){
  if(code==="freeze"){frozen=true;return}
  if(code==="control.stop")stopped=true;
  if(frozen)return;
  if(code.startsWith("control.")){status=http;count=undefined}
  if(code==="query.window"){status=undefined;count=undefined}
  if(code==="pair.type")layer=model;
  else if(!code.startsWith("pair."))layer=undefined;
  stage=code;
  if(op)operation=op;
  if(http!==undefined)status=http;
  if(events!==undefined)count=events;
 }
 const measure=collector(config,transport,pause,mark);
 let from,to;
 check(host.test(config.HOST)&&["E","F"].includes(config.PHASE));
 check(/^\d{13}$/.test(config.START)&&typeof measure==="function");
 const send=async req=>{
  const report={step:++ordinal,stage:"guard"};
  if(config.PHASE==="E"&&!frozen)report.action=["anonymous","stopAsDriver","driverAsStop",
   "wrongPhase","authenticated","shutdown","postStop"][ordinal-1];
  if(frozen)emergency=report;else primary=report;
  const url=new URL(req.url);
  check(url.origin==="https://"+config.HOST&&req.method==="POST"&&req.redirect==="manual"&&!req.body);
  if(url.pathname!=="/q810/stop")check(within(config)&&Date.now()+200000<Number(config.START)+(config.PHASE==="E"?120:210)*60000);
  from=Date.now();
  const signal=AbortSignal.timeout(12000);
  let response,reader,offset=0;
  try{
   report.stage="connect";
   response=await transport(req,{signal,redirect:"manual"});
   report.http=response.status;
   report.stage="redirect";
   check(!response.redirected&&(!response.url||response.url===req.url));
   report.stage="http";
   const denial=config.PHASE==="E"&&!frozen&&(ordinal<=4||ordinal===7);
   check(response.status===(denial?403:200));
   report.stage="body";
   const data=new Uint8Array(2048);
   reader=response.body?.getReader();
   while(reader){
    const {done,value}=await reader.read();
    if(done)break;
    if(value.byteLength>data.length-offset){report.stage="size";check(false)}
    data.set(value,offset);offset+=value.byteLength;
   }
   report.stage="decode";
   const copy=new Response(offset?data.subarray(0,offset):null,{status:response.status,headers:response.headers});
   to=Date.now();
   report.stage="received";
   return copy;
  }catch(error){
   if(signal.aborted||error?.name==="TimeoutError")report.stage="timeout";
   else if(report.stage==="connect"){
    const code=error?.cause?.code??error?.code;
    if(["ENOTFOUND","EAI_AGAIN"].includes(code))report.stage="dns";
    if(["ECONNRESET","UND_ERR_SOCKET","EPIPE"].includes(code))report.stage="socket";
    if(["ETIMEDOUT","UND_ERR_CONNECT_TIMEOUT"].includes(code))report.stage="timeout";
    if(["CERT_HAS_EXPIRED","UNABLE_TO_VERIFY_LEAF_SIGNATURE","ERR_TLS_CERT_ALTNAME_INVALID"].includes(code))report.stage="tls";
   }
   try{(reader??response?.body)?.cancel()?.catch(()=>{})}catch{}
   throw Error("control failed");
  }finally{report.bytes=offset;report.elapsed=Date.now()-from}
 };
 const client=driver(config,send,mark);
 let started=false;
 return {
  async stop(){try{await client.stop()}catch{throw Error("Q810 shutdown unverified")}},
  async run(){
   check(!started&&within(config));started=true;
   const reports=[];
   try{
    await client.run(async row=>{
     const evidence=await measure(row.op,from,to);
     mark("cpu.margin",row.op);
     layer=evidence.find(x=>x.cpu+x.precision>7)?.layer;
     reports.push({...row,elapsed:to-from,metrics:review(row.op,evidence)});
     return true;
    });
    const stop=reports.pop();
    check(stop.op==="stop");
    return {reports,stop};
   }catch{throw halt(operation,stage,stopped,status,count,layer,primary,emergency)}
  }
 };
}
