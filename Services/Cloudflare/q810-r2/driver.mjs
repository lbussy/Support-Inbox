import {ops,check,host} from "./plan.mjs";
export function driver(config,transport){
 const {HOST,DRIVER,STOP}=config;
 check(host.test(HOST)&&[DRIVER,STOP].every(x=>/^[0-9a-f]{64}$/.test(x))&&DRIVER!==STOP);
 let calls=0,failed=false;
 async function call(op,key,expected=200){
  check(op==="stop"||(!failed&&++calls<=(config.PHASE==="E"?9:99)));
  const req=new Request("https://"+HOST+"/q810/"+op,{method:"POST",redirect:"manual",
    headers:key?{Authorization:"Bearer "+key}:{}});
  const r=await transport(req);
  check(r.status===expected&&!r.redirected&&(!r.url||r.url===req.url));
  if(expected===403){check(!(await r.text()));return}
  const data=await r.json();
  check(r.headers.get("cache-control")==="no-store");
  return data;
 }
 let stopping;
 const stop=()=>{
  failed=true;
  return stopping??=call("stop",STOP).then(row=>check(row.stopped===true));
 };
 async function run(review){
  try{
   if(config.PHASE==="E"){
    await call("probe",null,403);
    await call("probe",STOP,403);
    await call("stop",DRIVER,403);
    await call("race",DRIVER,403);
    check((await call("probe",DRIVER)).probe);
    check(await review({op:"probe"}));
    await stop();
    check(await review({op:"stop"}));
    check((await transport(new Request("https://"+HOST+"/q810/probe",{method:"POST",redirect:"manual",headers:{Authorization:"Bearer "+DRIVER}}))).status===403);
    return;
   }
   check(config.PHASE==="F");
   let step=0,reads=0,links=0;
   for(const [op,status] of Object.entries(ops)){
    const started=Date.now();
    const row=await call(op,DRIVER);
    reads+=op==="race"?2:["closed","pr","repeat"].includes(op)?1:0;
    if(["race","followup","private","partial","shutdown"].includes(op))links+=2;
    check(Object.keys(row).sort().join()==="bytes,links,op,reads,result,step"&&
      row.op===op&&row.result===status&&row.step===++step&&row.reads===reads&&row.links===links&&row.bytes<=1048576);
    check(await review({...row,elapsed:Date.now()-started}));
   }
   await stop();
   check(await review({op:"stop"}));
  }catch{
   if(!failed)await stop();
   throw Error("Driver halted");
  }
 }
 return {run,stop};
}
