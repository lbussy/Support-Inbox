import {seed} from "./seed.mjs";
import candidate from "./front.mjs";
import Core,{Screen} from "./candidate.mjs";
import {DurableObject} from "cloudflare:workers";
import {driver} from "./driver.mjs";
import {check,repo} from "./plan.mjs";
const cfg={HOST:"si-q810-r2.offline.workers.dev",OPEN:"101",CLOSED:"102",PR:"103",
 DRIVER:"1".repeat(64),STOP:"2".repeat(64),ADMIN:"3".repeat(64),KEY:"4".repeat(64),READER:"5".repeat(64)};
export class Test extends DurableObject {
 async run(scenario){
  const e={...cfg,START:String(Date.now()-1000),PHASE:"E"};
  let calls=0;
  const core=()=>{const {DRIVER,STOP,HOST,...rest}=e;return {...rest,SEAL:"7".repeat(64)}};
  if(scenario!=="empty")seed(this.ctx,core());
  let screen=new Screen(this.ctx,core());
  const sql=screen.sql;
  const invalid={
   empty:null,
   nullKey:"INSERT INTO screen VALUES(NULL,1)",
   extraIndex:"CREATE INDEX rogue ON screen(n)",
   foreign:"INSERT INTO screen VALUES('r11.start',"+e.START+"),('r11.E',1),('r11.unknown',1)",
   noR10:"DELETE FROM screen WHERE k GLOB 'r7.*'",
   wrongR10:"UPDATE screen SET n=n+1 WHERE k='r7.start'",
   missingStop:"DELETE FROM screen WHERE k='r7.Estop'",
   doubleR10:"UPDATE screen SET n=2 WHERE k='r7.E'",
   priorF:"INSERT INTO screen VALUES('r7.F',1)",
   future:"INSERT INTO screen VALUES('r11.unknown',1)",
   wrong:"UPDATE screen SET n=n+1 WHERE k='start'",
   missing:"DELETE FROM screen WHERE k='Estop'",
   extra:"INSERT INTO screen VALUES('F',1)",
   repeat:"UPDATE screen SET n=2 WHERE k='E'",
   schema:"ALTER TABLE sealed ADD COLUMN surprise TEXT",
   forged:"INSERT INTO screen VALUES('r11.start',"+e.START+"),('r11.E',1)",
   dirty:"INSERT INTO sealed VALUES(1,x'00',x'00')",
   drift:"CREATE TABLE grants(id INTEGER)",
   used:"INSERT INTO screen VALUES('r11.start',"+e.START+")"
  };
  if(Object.hasOwn(invalid,scenario)){
   if(invalid[scenario])sql.exec(invalid[scenario]);
   if(scenario==="forged")sql.exec("INSERT INTO sealed VALUES(1,x'00',x'00')");
   const snapshot=()=>JSON.stringify(scenario==="empty"?sql.exec("SELECT name FROM sqlite_schema").toArray():sql.exec("SELECT * FROM screen ORDER BY k").toArray());
   const before=snapshot();
   check(await screen.execute("probe","E")===null);
   check(await screen.execute("stop","E")===null);
   check(snapshot()===before);
   if(scenario==="forged")check(sql.exec("SELECT count(*) AS n FROM sealed").one().n===1);
   return true;
  }
  e.SCREEN={idFromName:n=>n,get:n=>{calls++;check(n==="Q810-r2");return screen}};
  const outer=()=>{const {DRIVER,STOP,HOST,START,PHASE}=e;return {DRIVER,STOP,HOST,START,PHASE,CORE:new Core(this.ctx,core())}};
  const send=r=>candidate.fetch(r,outer());
  const req=(op,key=e.DRIVER,host=e.HOST)=>new Request("https://"+host+"/q810/"+op,
     {method:"POST",headers:{Authorization:"Bearer "+key}});
  for(const r of [req("probe","wrong"),req("probe",e.DRIVER,"bad.invalid"),req("stop"),req("race"),req("unknown")])
    check((await send(r)).status===403);
  for(const changed of [{PHASE:"OFF"},{START:"1000000000000"},{START:"4000000000000"},{KEY:e.STOP},{OPEN:e.PR},{INBOX:"bad"}])
   check((await candidate.fetch(req("probe"),{...outer(),...changed})).status===403);
  check(calls===0);
  if(scenario==="limits"){
   for(const [k,max] of [["reads",10],["links",12],["issue",1],["pin",5],["F",25]]){
    for(let i=0;i<max;i++)screen.add(k,max);
    let threw=false;try{screen.add(k,max)}catch{threw=true}
    check(threw&&screen.get(k)===max);
   }
   return true;
  }
  await driver(e,send).run(async()=>true);
  check(screen.get("Estop")===1&&screen.get("E")===1);
  check(sql.exec("SELECT n FROM screen WHERE k='start'").one().n===1797784723000);
  check(sql.exec("SELECT n FROM screen WHERE k='Estop'").one().n===1);
  const prior=()=>JSON.stringify(sql.exec("SELECT k,n FROM screen WHERE k NOT GLOB 'r11.*' ORDER BY k").toArray());
  const saved=prior();
  check(sql.exec("SELECT n FROM screen WHERE k='r7.start'").one().n===1797792113000);
  check(sql.exec("SELECT n FROM screen WHERE k='r7.Estop'").one().n===1);
  check(await screen.execute("probe","E")===null);
  e.PHASE="F";e.DRIVER="6".repeat(64);
  check((await send(req("malformed",cfg.DRIVER))).status===403);
  if(scenario==="reset"){
   e.START=String(+e.START+1);screen=new Screen(this.ctx,core());
   check((await send(req("malformed"))).status===403&&screen.get("Fstop")===0);
   return true;
  }
  let count=0,failed=false;
  try{
   await driver(e,async r=>{
    if(scenario==="disconnect"&&r.url.endsWith("/closed"))throw Error();
    screen=new Screen(this.ctx,core());
    if(scenario==="tamper"&&r.url.endsWith("/followup"))screen.sql.exec("UPDATE sealed SET data=zeroblob(22) WHERE n=1");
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
   }).run(async row=>{if(row.op!=="stop")count++;return scenario!=="telemetry"});
  }catch{failed=true}
  check(screen.get("Fstop")===1&&screen.sql.exec("SELECT COUNT(*) AS c FROM sealed").one().c===0);
  if(scenario==="complete"){
   check(!failed&&count===25&&screen.get("issue")===1&&screen.get("pin")===4&&screen.get("reads")===5&&screen.get("links")===10);
  }else if(scenario==="tamper")check(failed&&count===15&&screen.get("pin")===0);
  else check(failed&&count===1&&screen.get("links")===0);
  check(prior()===saved);
  check((await send(req("race"))).status===403);
  return true;
 }
}
export default {
 async test(_,env){
  await driver({...cfg,PHASE:"E"},req=>env.FRONT.fetch(req)).run(async()=>true);
  console.log("PASS local service and SQLite object RPC");
  for(const name of ["nullKey","extraIndex","foreign","noR10","wrongR10","missingStop","doubleR10","priorF","future","forged","schema","empty","wrong","missing","extra","repeat","dirty","drift","used","limits","reset","disconnect","telemetry","stop","tamper","complete"]){
   check(await env.TEST.get(env.TEST.idFromName(name+crypto.randomUUID())).run(name));
   console.log("PASS",name);
  }
  const result=await (await fetch("https://counts.invalid/")).json();
  console.log(result);check(result.other===0&&result.reads===11);
  console.log("PASS only eleven offline GitHub fixture calls across tests; no other provider dispatch");
 }
};
