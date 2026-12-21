import candidate,{Screen} from "./candidate.mjs";
import {DurableObject} from "cloudflare:workers";
import {driver} from "./driver.mjs";
import {check,repo} from "./plan.mjs";
const cfg={HOST:"si-q810-r1.offline.workers.dev",OPEN:"101",CLOSED:"102",PR:"103",
 DRIVER:"1".repeat(64),STOP:"2".repeat(64),ADMIN:"3".repeat(64),KEY:"4".repeat(64),READER:"5".repeat(64)};
export class Test extends DurableObject {
 async run(scenario){
  const e={...cfg,START:String(Date.now()-1000),PHASE:"E"};
  let calls=0;
  let screen=new Screen(this.ctx,e);
  e.SCREEN={idFromName:n=>n,get:n=>{calls++;check(n==="Q810-r1");return screen}};
  const send=r=>candidate.fetch(r,e);
  const req=(op,key=e.DRIVER,host=e.HOST)=>new Request("https://"+host+"/q810/"+op,
     {method:"POST",headers:{Authorization:"Bearer "+key}});
  for(const r of [req("probe","wrong"),req("probe",e.DRIVER,"bad.invalid"),req("stop"),req("race"),req("unknown")])
    check((await send(r)).status===403);
  for(const changed of [{PHASE:"OFF"},{START:"1000000000000"},{START:"4000000000000"},{KEY:e.STOP},{OPEN:e.PR},{INBOX:"bad"}])
   check((await candidate.fetch(req("probe"),{...e,...changed})).status===403);
  check(calls===0);
  if(scenario==="limits"){
   for(const [k,max] of [["reads",10],["links",12],["issue",1],["pin",5],["F",25]]){
    for(let i=0;i<max;i++)screen.add(k,max);
    let threw=false;try{screen.add(k,max)}catch{threw=true}
    check(threw&&screen.get(k)===max);
   }
   return true;
  }
  await driver(e,send).run();
  screen=new Screen(this.ctx,e);e.PHASE="F";e.DRIVER="6".repeat(64);
  check((await send(req("malformed",cfg.DRIVER))).status===403);
  if(scenario==="reset"){
   e.START=String(+e.START+1);
   check((await send(req("malformed"))).status===403&&screen.get("Fstop")===1);
   return true;
  }
  let count=0,failed=false;
  try{
   await driver(e,async r=>{
    if(scenario==="disconnect"&&r.url.endsWith("/closed"))throw Error();
    const pending=send(r);
    if(scenario==="stop"&&r.url.endsWith("/closed")){
     let started=false;
     for(let i=0;i<50&&!started;i++)started=await (await fetch("https://counts.invalid/start")).json();
     check(started);
     check(screen.get("reads")===1);
     check((await send(req("stop",e.STOP))).status===200);
     await (await fetch("https://counts.invalid/resume")).json();
    }
    return pending;
   }).run(async row=>{count++;return scenario!=="telemetry"});
  }catch{failed=true}
  check(screen.get("Fstop")===1);
  if(scenario==="complete"){
   check(!failed&&count===25&&screen.get("issue")===1&&screen.get("pin")===4&&screen.get("reads")===5&&screen.get("links")===10);
  }else check(failed&&count===1&&screen.get("links")===0);
  check((await send(req("race"))).status===403);
  return true;
 }
}
export default {
 async test(_,env){
  for(const name of ["limits","reset","disconnect","telemetry","stop","complete"]){
   check(await env.TEST.get(env.TEST.idFromName(name+crypto.randomUUID())).run(name));
   console.log("PASS",name);
  }
  const result=await (await fetch("https://counts.invalid/")).json();
  console.log(result);check(result.other===0&&result.reads===6);
  console.log("PASS only six offline GitHub fixture calls across tests; no other provider dispatch");
 }
};
