import {ops,check,id} from "./plan.mjs";

export async function exercise(screen,op,send,number,env,paths,calls){
 const issue=()=>send("issues/"+number+"/uploads",op==="malformed"?"{}":'{"client_protocol":2}');
 const invite=(a,b,k)=>send("invitations/"+a,JSON.stringify(b),k);
 const expected=ops[op],admin=env.PIN_ADMIN,reader=env.PIN_READER;
 let response;
 if(op==="race"){
  const pair=await Promise.all([issue(),issue()]);
  check(pair.map(x=>x.status).sort().join()==="200,429");
  response=pair.find(x=>x.ok);
 }else if(["malformed","closed","pr","repeat","outage","stale"].includes(op)){
  response=await issue();
  check(calls()===(op==="malformed"?0:1));
 }else if(op.startsWith("create")){
  const n=+op.at(-1);
  response=await invite("create",{id:id(n)},admin);
  if(response.status===201){
   const data=await response.json();
   check(data.id===id(n)&&/^\d{6}$/.test(data.pin));
   screen.pins.set(n,data.pin);
  }
 }else if(["revoke","status","spent"].includes(op)){
  const n=op==="revoke"?5:op==="spent"?3:1;
  response=await invite(n===5?"revoke":"status",{id:id(n)},n===5?admin:reader);
  const row=await response.json();
  check(row.id===id(n)&&row.state===(n===5?"revoked":n===3?"consumed":"active")&&!("pin" in row));
 }else if(["history","next","wrongRole"].includes(op)){
  response=await invite("grants",{after:op==="next"?"5":"0"},op==="wrongRole"?admin:reader);
  if(expected===200){
   const {rows}=await response.json();
   check(rows.length===(op==="next"?0:5));
   rows.forEach((r,i)=>check(r.seq===i+1&&r.invitation===(i?id(i):null)&&
     Object.keys(r).sort().join()==="invitation,issued,seq,stem"));
  }
 }else if(op==="recovery"){
  env.ISSUE_MODE="closed";
  check((await issue()).status===403&&calls()===0&&screen.get("issue")===1);
  response=await invite("create",{id:id(7)},admin);
 }else{
  const n={followup:1,replay:1,private:2,partial:3,shutdown:4}[op];
  const receipt={issue_url:null,case_id:"ABCD-0123-456"+n,artifact_id:String(n).repeat(32)};
  check(receipt.issue_url===null&&screen.pins.has(n));
  const {case_id,artifact_id}=receipt;
  response=await invite("redeem",{pin:screen.pins.get(n),case_id,artifact_id});
  if(op!=="replay"){
   const row=screen.sql.exec("SELECT * FROM invitations WHERE id=?",id(n)).toArray()[0];
   check(row.state==="consumed"&&row.case_id===case_id&&row.artifact_id===artifact_id);
  }
 }
 check(response.status===expected);
 if(paths.length){
  const row=screen.sql.exec("SELECT stem FROM grants ORDER BY rowid DESC LIMIT 1").toArray()[0];
  check(paths.length===2&&[".tar.gz.age",".receipt.json"].every(s=>paths.includes("/Incoming/"+row.stem+s)));
  if(expected===200){
   const data=await response.json();
   check(Object.keys(data).sort().join()==="bundle,receipt"&&data.bundle!==data.receipt);
  }
 }
 check(paths.length===(["race","followup","private","partial","shutdown"].includes(op)?2:0));
}
