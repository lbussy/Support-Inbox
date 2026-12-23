// Only local operator decisions cross the reporting boundary.
import {ops} from "./plan.mjs";
const reports=new WeakMap();
const stages=new Set("control.transport control.response control.denial control.result control.stop control.poststop".split(" "));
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
export function halt(op,code,stop,status,primary,emergency,verified){
 const error=Error("Q810 halted");
 const detail={
  operation:["probe","stop",...Object.keys(ops)].includes(op)?op:"unknown",
  reason:stages.has(code)?code:"unverified",
  shutdown:stop===true?"acknowledged":"unverified"
 };
 if(Number.isInteger(verified)&&verified>=0&&verified<=10)detail.functionalVerified=verified;
 if(Number.isInteger(status)&&status>=100&&status<=599)detail.http=status;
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
