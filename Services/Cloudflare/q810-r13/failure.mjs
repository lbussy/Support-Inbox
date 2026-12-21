// Only local operator decisions cross the reporting boundary.
import {ops} from "./plan.mjs";
const reports=new WeakMap();
const stages=new Set(("control.transport control.response control.denial control.result control.stop control.poststop "+
 "query.window query.delay query.transport query.http query.format query.size query.decode query.duplicate query.number query.envelope query.expired query.successMissing query.successType query.unsuccessful query.errorsType query.errorsPresent query.messagesType query.messagesPresent query.result query.run query.events query.status query.account query.sampling query.continuation query.count "+
 "event.privacy event.dataset event.time event.version event.sample event.identity event.outcome event.model pair.type pair.marker pair.request pair.time cpu.margin").split(" "));
function safeControl(value){
 if(!value||!Number.isInteger(value.step)||value.step<1||value.step>100)return;
 const out={step:value.step,stage:["guard","connect","dns","socket","timeout","tls","redirect",
  "http","body","size","decode","received"].includes(value.stage)?value.stage:"unknown"};
 if(Number.isInteger(value.http)&&value.http>=100&&value.http<=599)out.http=value.http;
 if(Number.isInteger(value.bytes)&&value.bytes>=0&&value.bytes<=2048)out.bytes=value.bytes;
 if(["anonymous","stopAsDriver","driverAsStop","wrongPhase","authenticated","shutdown","postStop"].includes(value.action))out.action=value.action;
 if(Number.isSafeInteger(value.elapsed)&&value.elapsed>=0)out.elapsed=Math.min(60000,value.elapsed);
 return Object.freeze(out);
}
export function halt(op,code,stop,status,count,layer,primary,emergency){
 const error=Error("Q810 halted");
 const detail={
  operation:["probe","stop",...Object.keys(ops)].includes(op)?op:"unknown",
  reason:stages.has(code)?code:"unverified",
  shutdown:stop===true?"acknowledged":"unverified"
 };
 if(["worker","object"].includes(layer))detail.layer=layer;
 if(Number.isInteger(status)&&status>=100&&status<=599)detail.http=status;
 if(Number.isInteger(count)&&count>=0)detail.events=Math.min(count,9);
 const control=safeControl(primary),recovery=safeControl(emergency);
 if(control){
  detail.control=control;
  if(code==="control.transport"||code==="control.poststop"&&control.stage!=="received"){
   detail.reason="control."+control.stage;
   if(control.http)detail.http=control.http;
  }
 }
 if(recovery)detail.emergency=recovery;
 reports.set(error,Object.freeze(detail));
 return error;
}
export const report=error=>reports.get(error);
