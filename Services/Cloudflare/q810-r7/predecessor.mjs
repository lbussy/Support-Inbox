// No writes, including a stop, on an unrecognized prior layout.
import {check} from "./plan.mjs";
const old=1797784723000;
function layout(sql){
 const schema=sql.exec("SELECT name,sql FROM sqlite_schema WHERE type IN ('table','trigger','view') AND name NOT GLOB 'sqlite_*' AND name NOT GLOB '_cf_*' ORDER BY name LIMIT 3").toArray();
 check(schema.length===2&&
  schema[0].sql==="CREATE TABLE screen(k TEXT PRIMARY KEY,n INTEGER NOT NULL)"&&
  schema[1].sql==="CREATE TABLE sealed(n INTEGER PRIMARY KEY,iv BLOB,data BLOB)");
 check(!sql.exec("SELECT 1 FROM sealed LIMIT 1").toArray().length);
}
export function predecessor(sql,start,op,phase){
 check(Number.isSafeInteger(start)&&start>old);
 const prior=sql.exec("SELECT k,n FROM screen WHERE k NOT GLOB 'r7.*' ORDER BY k LIMIT 4").toArray();
 check(JSON.stringify(prior.map(r=>[r.k,r.n]))===JSON.stringify([["E",1],["Estop",1],["start",old]]));
 const current=sql.exec("SELECT k,n FROM screen WHERE k GLOB 'r7.*' LIMIT 20").toArray();
 if(!current.length){
  check(phase==="E"&&op==="probe"&&sql.databaseSize<=1048576);
  layout(sql);
  sql.exec("INSERT INTO screen VALUES('r7.start',?)",start);
  return;
 }
 const state=new Map(current.map(r=>[r.k.slice(3),r.n]));
 check(state.get("start")===start&&state.get("E")===1);
 if(phase==="E"){
  check(op==="stop"&&current.length===2);
  layout(sql);
 }else{
  check(phase==="F"&&state.get("Estop")===1);
  if(!state.has("F")){
   check(current.length===3);
   layout(sql);
  }
 }
}
