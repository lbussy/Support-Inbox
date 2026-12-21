// Only local operator decisions cross the reporting boundary.
import {ops} from "./plan.mjs";
const reports=new WeakMap();
const stages=new Set(("control.transport control.response control.denial control.result control.stop control.poststop "+
 "query.window query.delay query.transport query.http query.format query.size query.decode query.duplicate query.number query.envelope query.expired query.successMissing query.successType query.unsuccessful query.errorsType query.errorsPresent query.messagesType query.messagesPresent query.result query.run query.events query.status query.account query.sampling query.continuation query.count "+
 "event.privacy event.dataset event.time event.version event.sample event.identity event.outcome event.model pair.type pair.marker pair.request pair.time cpu.margin").split(" "));
export function halt(op,code,stop,status,count,layer){
 const error=Error("Q810 halted");
 const detail={
  operation:["probe","stop",...Object.keys(ops)].includes(op)?op:"unknown",
  reason:stages.has(code)?code:"unverified",
  shutdown:stop===true?"acknowledged":"unverified"
 };
 if(["worker","object"].includes(layer))detail.layer=layer;
 if(Number.isInteger(status)&&status>=100&&status<=599)detail.http=status;
 if(Number.isInteger(count)&&count>=0)detail.events=Math.min(count,9);
 reports.set(error,Object.freeze(detail));
 return error;
}
export const report=error=>reports.get(error);
