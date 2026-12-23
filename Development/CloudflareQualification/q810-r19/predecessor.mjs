// No writes, including a stop, on an unrecognized prior layout.
import {check} from "./plan.mjs";
function layout(sql){
 const schema=sql.exec("SELECT name,sql FROM sqlite_schema WHERE name NOT GLOB 'sqlite_*' AND name NOT GLOB '_cf_*' ORDER BY name LIMIT 3").toArray();
 check(schema.length===2&&
  schema[0].sql==="CREATE TABLE screen(k TEXT PRIMARY KEY,n INTEGER NOT NULL)"&&
  schema[1].sql==="CREATE TABLE sealed(n INTEGER PRIMARY KEY,iv BLOB,data BLOB)");
 check(!sql.exec("SELECT 1 FROM sealed LIMIT 1").toArray().length);
}
export function predecessor(sql,start,op,phase,priorState){
 check(Number.isSafeInteger(start)&&start>1797853519000&&priorState==="r16-stopped");
 const current=sql.exec("SELECT k,n FROM screen WHERE k GLOB 'r19.*' LIMIT 20").toArray();
 if(!current.length){
  check(phase==="E"&&op==="probe"&&sql.databaseSize<=1048576);
  layout(sql);
  // Only the stopped predecessor matters. Never reset old state or resume
  // a partial R19. Historical usage totals are not admission criteria.
  const previous=sql.exec("SELECT n FROM screen WHERE k='r16.start'").one().n;
  check(Number.isSafeInteger(previous)&&previous>0&&previous<start);
  check(sql.exec("SELECT count(*) AS n FROM screen WHERE k IN ('r16.Estop','r16.Fstop') AND n=1").one().n===2);
  check(!sql.exec("SELECT 1 FROM screen WHERE k IS NULL OR (k GLOB '*.start' AND k!='r16.start' AND n>=?) OR k GLOB 'r17.*' OR k GLOB 'r18.*' LIMIT 1",previous).toArray().length);
  sql.exec("INSERT INTO screen VALUES('r19.start',?)",start);
  return;
 }
 check(current.length<=9);
 const limits={start:start,E:1,Estop:1,F:9,Fstop:1,links:6,reads:5,issue:1,pin:2};
 for(const {k,n} of current){
  const key=k.slice(4);
  check(Object.hasOwn(limits,key)&&Number.isSafeInteger(n)&&n>0&&n<=limits[key]);
 }
 const state=new Map(current.map(r=>[r.k.slice(4),r.n]));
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
