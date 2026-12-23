// No writes, including a stop, on an unrecognized prior layout.
import {check} from "./plan.mjs";
const old=1797784723000, last=1797792113000;
function layout(sql){
 const schema=sql.exec("SELECT name,sql FROM sqlite_schema WHERE name NOT GLOB 'sqlite_*' AND name NOT GLOB '_cf_*' ORDER BY name LIMIT 3").toArray();
 check(schema.length===2&&
  schema[0].sql==="CREATE TABLE screen(k TEXT PRIMARY KEY,n INTEGER NOT NULL)"&&
  schema[1].sql==="CREATE TABLE sealed(n INTEGER PRIMARY KEY,iv BLOB,data BLOB)");
 check(!sql.exec("SELECT 1 FROM sealed LIMIT 1").toArray().length);
}
export function predecessor(sql,start,op,phase){
 check(Number.isSafeInteger(start)&&start>last);
 const prior=sql.exec("SELECT k,n FROM screen WHERE k IS NULL OR k NOT GLOB 'r11.*' ORDER BY k LIMIT 7").toArray();
 check(JSON.stringify(prior.map(r=>[r.k,r.n]))===JSON.stringify([
  ["E",1],["Estop",1],["r7.E",1],["r7.Estop",1],["r7.start",last],["start",old]
 ]));
 const current=sql.exec("SELECT k,n FROM screen WHERE k GLOB 'r11.*' LIMIT 20").toArray();
 if(!current.length){
  check(phase==="E"&&op==="probe"&&sql.databaseSize<=1048576);
  layout(sql);
  sql.exec("INSERT INTO screen VALUES('r11.start',?)",start);
  return;
 }
 check(current.length<=9);
 const limits={start:start,E:1,Estop:1,F:25,Fstop:1,links:12,reads:10,issue:1,pin:5};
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
