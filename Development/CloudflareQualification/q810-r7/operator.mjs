import {halt} from "./failure.mjs";
// No action at import. Supply only the Gate C frozen private configuration.
// This module never provisions resources or creates a campaign clock.
import {driver} from "./driver.mjs";
import {check,host,within} from "./plan.mjs";
import {review} from "./metrics.mjs";

import {collector} from "./telemetry.mjs";
export function operator(config,transport=globalThis.fetch,pause=ms=>new Promise(resolve=>setTimeout(resolve,ms))){
 config=Object.freeze({...config});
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
  const url=new URL(req.url);
  check(url.origin==="https://"+config.HOST&&req.method==="POST"&&req.redirect==="manual"&&!req.body);
  if(url.pathname!=="/q810/stop")check(within(config)&&Date.now()+200000<Number(config.START)+(config.PHASE==="E"?120:210)*60000);
  from=Date.now();
  const response=await transport(req,{signal:AbortSignal.timeout(12000),redirect:"manual"});
  check(!response.redirected&&(!response.url||response.url===req.url));
  const data=new Uint8Array(2048),reader=response.body?.getReader();
  let offset=0;
  while(reader){
   const {done,value}=await reader.read();
   if(done)break;
   if(offset+value.length>data.length){await reader.cancel();check(false)}
   data.set(value,offset);offset+=value.length;
  }
  to=Date.now();
  return new Response(data.subarray(0,offset),{status:response.status,headers:response.headers});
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
   }catch{throw halt(operation,stage,stopped,status,count,layer)}
  }
 };
}
