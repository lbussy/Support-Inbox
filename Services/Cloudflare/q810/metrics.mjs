import {check} from "./plan.mjs";

// Inputs are per-invocation measurements in ms. Use the conservative upper
// edge for floor-rounded readings. Never infer CPU from wall time.
export function summarize(rows) {
 const groups=new Map();
 for(const {operation,layer,cpu,precision} of rows){
  check(["worker","object"].includes(layer)&&/^[a-zA-Z0-9]+$/.test(operation));
  check(Number.isFinite(cpu)&&cpu>=0&&Number.isFinite(precision)&&precision>=0);
  const key=layer+"."+operation;
  if(!groups.has(key))groups.set(key,[]);
  groups.get(key).push(cpu+precision);
 }
 check(groups.size>0);
 const out={};
 for(const [key,values] of groups){
  values.sort((a,b)=>a-b);
  const count=values.length, maximum=values.at(-1);
  const p95=values[Math.ceil(count*.95)-1],p99=values[Math.ceil(count*.99)-1];
  out[key]={count,maximum,p95,p99,screenOnly:true,withinMargins:maximum<10&&p95<=7&&p99<=8};
 }
 return out;
}
export function review(operation,measurement){
 check(measurement?.clear===true && Array.isArray(measurement.rows));
 const result=summarize(measurement.rows);
 check(Object.keys(result).length===2);
 for(const layer of ["worker","object"])check(result[layer+"."+operation]?.withinMargins);
 return result;
}
